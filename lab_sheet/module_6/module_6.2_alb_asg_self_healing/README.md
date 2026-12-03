# Module 6.2 (M6-T2): ALB, Auto Scaling Self-Healing & Load Balancer Metrics

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** An Application Load Balancer costs ~2 US cents/hour and each `t3.micro` ~1 cent/hour. **Always run Lab 6 (Clean Up) before logging out.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_6/module_6.2_alb_asg_self_healing

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
```

> [!TIP]
> **Session Disconnected?** Reconnect to `ec2-cli`, `cd` back into `module_6.2_alb_asg_self_healing`, and run `source recover.sh` to reload `$VPC`, `$S1`, `$S2`, `$ALBSG`, `$WEBSG`, `$TG`, `$ALB`, and `$DNS`!

---

## Lab 1: Build the Stack

**What this step does:** Looks up the default VPC and two `t3.micro`-supported subnets (`us-east-1a`, `us-east-1b`), creates layered security groups (`corecompute-lab-alb-sg` and `corecompute-lab-web-sg`), creates Launch Template `corecompute-lab-lt` using `userdata.sh`, creates Target Group `corecompute-lab-tg` + ALB `corecompute-lab-alb` + HTTP:80 Listener, and launches Auto Scaling Group `corecompute-lab-asg` (`min=1`, `max=3`, `desired=2`, `ELB` health check, `300s` grace period).

### 1. Default VPC, Subnets & Security Groups
```bash
VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query "Vpcs[0].VpcId" --output text)
echo "VPC=$VPC"

aws ec2 describe-instance-type-offerings --location-type availability-zone \
  --filters Name=instance-type,Values=t3.micro --query "InstanceTypeOfferings[].Location" --output text

S1=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1a --query "Subnets[0].SubnetId" --output text)
S2=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1b --query "Subnets[0].SubnetId" --output text)
echo "Subnets: $S1 $S2"

ALBSG=$(aws ec2 create-security-group --group-name corecompute-lab-alb-sg --description "lab alb" --vpc-id $VPC --query GroupId --output text)
WEBSG=$(aws ec2 create-security-group --group-name corecompute-lab-web-sg --description "lab web" --vpc-id $VPC --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $ALBSG --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $WEBSG --protocol tcp --port 80 --source-group $ALBSG
```

### 2. Launch Template, Target Group, ALB, Listener & Auto Scaling Group
```bash
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
UD=$(base64 -w0 userdata.sh)

aws ec2 create-launch-template --launch-template-name corecompute-lab-lt \
  --launch-template-data "{\"ImageId\":\"$AMI\",\"InstanceType\":\"t3.micro\",\"SecurityGroupIds\":[\"$WEBSG\"],\"UserData\":\"$UD\"}" \
  --query LaunchTemplate.LaunchTemplateName --output text

TG=$(aws elbv2 create-target-group --name corecompute-lab-tg --protocol HTTP --port 80 --vpc-id $VPC --health-check-path / --query "TargetGroups[0].TargetGroupArn" --output text)
ALB=$(aws elbv2 create-load-balancer --name corecompute-lab-alb --subnets $S1 $S2 --security-groups $ALBSG --query "LoadBalancers[0].LoadBalancerArn" --output text)
aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 \
  --default-actions Type=forward,TargetGroupArn=$TG --query "Listeners[0].ListenerArn" --output text

DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query "LoadBalancers[0].DNSName" --output text)
echo "ALB DNS: http://$DNS/"

aws autoscaling create-auto-scaling-group --auto-scaling-group-name corecompute-lab-asg \
  --launch-template LaunchTemplateName=corecompute-lab-lt,Version='$Default' \
  --min-size 1 --max-size 3 --desired-capacity 2 \
  --vpc-zone-identifier "$S1,$S2" --target-group-arns $TG \
  --health-check-type ELB --health-check-grace-period 300
```

---

## Lab 2: Targets and Traffic

*(Wait ~3 minutes for both instances to finish `httpd` install and pass health checks.)*

```bash
aws elbv2 describe-target-health --target-group-arn $TG \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text

DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query "LoadBalancers[0].DNSName" --output text)
for i in 1 2 3; do curl -s http://$DNS/; done
```

---

## Lab 3: Break a Target on Purpose

**What this step does:** Revokes port 80 from `$ALBSG` on `$WEBSG`, waits 1–2 minutes for 2 failed health checks, confirms both targets become `unhealthy` (`Target.Timeout`), and observes `HTTP 000` (fail-open timeout).

```bash
aws ec2 revoke-security-group-ingress --group-id $WEBSG --protocol tcp --port 80 --source-group $ALBSG
sleep 90

aws elbv2 describe-target-health --target-group-arn $TG \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason]" --output text
curl -s -o /dev/null -w "HTTP %{http_code}\n" --max-time 10 http://$DNS/
```

---

## Lab 4: Self-Healing

**What this step does:** Restores the port 80 rule on `$WEBSG` and watches the Auto Scaling group terminate the unhealthy instances and launch fresh healthy replacements.

```bash
aws ec2 authorize-security-group-ingress --group-id $WEBSG --protocol tcp --port 80 --source-group $ALBSG
```

Run this every ~1 minute for up to 5 minutes until two new targets are `healthy`:
```bash
aws autoscaling describe-scaling-activities --auto-scaling-group-name corecompute-lab-asg --max-items 6 \
  --query "Activities[].[StatusCode,Description]" --output text
aws elbv2 describe-target-health --target-group-arn $TG \
  --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
```

---

## Lab 5: Read the Load Balancer Metrics

**What this step does:** Sends 200 HTTP requests to the ALB, then inspects **EC2 → Load Balancers → `corecompute-lab-alb` → Monitoring** (`1h` range) for the 200-request spike, Target Response Time, and empty Target 5XX/4XX error graphs.

```bash
for i in $(seq 1 200); do curl -s -o /dev/null http://$DNS/; done; echo BURST DONE
```
*(Wait 2–5 minutes, open **EC2 → Load Balancers → `corecompute-lab-alb` → Monitoring → 1h**, refresh, and capture screenshots of Requests, Target Response Time, and the Target 5XXs / 4XXs error graphs.)*

---

## Lab 6: Clean Up

```bash
source recover.sh

aws autoscaling delete-auto-scaling-group --auto-scaling-group-name corecompute-lab-asg --force-delete
aws elbv2 delete-load-balancer --load-balancer-arn $ALB
sleep 60
aws elbv2 delete-target-group --target-group-arn $TG
aws ec2 delete-launch-template --launch-template-name corecompute-lab-lt
sleep 120
aws ec2 delete-security-group --group-id $WEBSG
aws ec2 delete-security-group --group-id $ALBSG

# Verify nothing remains (all 3 should print no corecompute-lab names)
aws autoscaling describe-auto-scaling-groups --query "AutoScalingGroups[?contains(AutoScalingGroupName,'corecompute-lab')].AutoScalingGroupName" --output text
aws elbv2 describe-load-balancers --query "LoadBalancers[?contains(LoadBalancerName,'corecompute-lab')].LoadBalancerName" --output text
aws ec2 describe-security-groups --filters "Name=group-name,Values=corecompute-lab-*" --query "SecurityGroups[].GroupName" --output text
```
