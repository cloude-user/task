# Module 4.3 (M4-T3): Application Load Balancer (ALB) & Network Load Balancer (NLB)

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** Two `t3.micro` servers, one ALB, and one NLB bill hourly while running. **Always run Lab 8 (Clean Up) the same day.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

**What this step does:** Prepares your EC2 control instance with Python, `pip`, and Git, clones the course repository containing `trust.json`, `ud1.sh`, and `ud2.sh`, and moves into the exact lab folder so all `file://` commands work immediately.

```bash
# 1. Update packages and install Python 3, pip, and Git (run once on a new EC2)
sudo yum update -y
sudo yum install python3 python3-pip git -y

# 2. Clone the course repository (skip if already cloned)
git clone https://github.com/cloude-user/task.git

# 3. Navigate into the Module 4.3 lab directory
cd ~/task/assignments/module_4/module_4.3_alb_nlb_health_checks

# 4. Verify helper files exist (trust.json, ud1.sh, ud2.sh)
ls -la
```

> [!TIP]
> **Running in Windows Git Bash instead of EC2?**  
> Run `export MSYS_NO_PATHCONV=1` first so Git Bash does not rewrite paths like `/api/*` or `/aws/service/...` into Windows paths, then `cd` into `assignments/module_4/module_4.3_alb_nlb_health_checks`.

---

## Lab 1: Build the Baseline (VPC, Subnets, SGs, IAM Role & 2 Web Servers)

**What we are building:** An isolated network (`10.30.0.0/16`) spanning two Availability Zones (`us-east-1a` and `us-east-1b`), two layered security groups, an SSM IAM role (so we can manage servers without SSH), and two Apache web servers (`web-1` and `web-2`).

### 1. Create VPC, Internet Gateway, Public Subnets & Route Table
**What this does:** Creates the `corecompute-lab-lb-vpc` network, attaches an Internet Gateway (`IGW`), creates two public subnets in different AZs with auto-public-IP enabled, and sets up a public route table (`0.0.0.0/0 -> IGW`).

* **Bash (EC2 / Git Bash):**
  ```bash
  export MSYS_NO_PATHCONV=1
  export AWS_DEFAULT_REGION=us-east-1
  T(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$2}]"; }

  V=$(aws ec2 create-vpc --cidr-block 10.30.0.0/16 --tag-specifications "$(T vpc corecompute-lab-lb-vpc)" --query Vpc.VpcId --output text)
  aws ec2 modify-vpc-attribute --vpc-id $V --enable-dns-hostnames

  IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(T internet-gateway corecompute-lab-lb-igw)" --query InternetGateway.InternetGatewayId --output text)
  aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $V

  SA=$(aws ec2 create-subnet --vpc-id $V --cidr-block 10.30.1.0/24 --availability-zone us-east-1a --tag-specifications "$(T subnet corecompute-lab-lb-subnet-a)" --query Subnet.SubnetId --output text)
  SB=$(aws ec2 create-subnet --vpc-id $V --cidr-block 10.30.2.0/24 --availability-zone us-east-1b --tag-specifications "$(T subnet corecompute-lab-lb-subnet-b)" --query Subnet.SubnetId --output text)
  for s in $SA $SB; do aws ec2 modify-subnet-attribute --subnet-id $s --map-public-ip-on-launch; done

  RT=$(aws ec2 create-route-table --vpc-id $V --tag-specifications "$(T route-table corecompute-lab-lb-rt)" --query RouteTable.RouteTableId --output text)
  aws ec2 create-route --route-table-id $RT --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
  for s in $SA $SB; do aws ec2 associate-route-table --route-table-id $RT --subnet-id $s; done
  ```
* **PowerShell (Windows):**
  ```powershell
  $env:AWS_DEFAULT_REGION = "us-east-1"
  function T($r,$n){ "ResourceType=$r,Tags=[{Key=Name,Value=$n}]" }
  $V = aws ec2 create-vpc --cidr-block 10.30.0.0/16 --tag-specifications (T vpc corecompute-lab-lb-vpc) --query Vpc.VpcId --output text
  aws ec2 modify-vpc-attribute --vpc-id $V --enable-dns-hostnames
  $IGW = aws ec2 create-internet-gateway --tag-specifications (T internet-gateway corecompute-lab-lb-igw) --query InternetGateway.InternetGatewayId --output text
  aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
  $SA = aws ec2 create-subnet --vpc-id $V --cidr-block 10.30.1.0/24 --availability-zone us-east-1a --tag-specifications (T subnet corecompute-lab-lb-subnet-a) --query Subnet.SubnetId --output text
  $SB = aws ec2 create-subnet --vpc-id $V --cidr-block 10.30.2.0/24 --availability-zone us-east-1b --tag-specifications (T subnet corecompute-lab-lb-subnet-b) --query Subnet.SubnetId --output text
  foreach ($s in $SA,$SB) { aws ec2 modify-subnet-attribute --subnet-id $s --map-public-ip-on-launch }
  $RT = aws ec2 create-route-table --vpc-id $V --tag-specifications (T route-table corecompute-lab-lb-rt) --query RouteTable.RouteTableId --output text
  aws ec2 create-route --route-table-id $RT --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
  foreach ($s in $SA,$SB) { aws ec2 associate-route-table --route-table-id $RT --subnet-id $s }
  ```

### 2. Create the Two Layered Security Groups
**What this does:** `corecompute-lab-lb-alb-sg` accepts HTTP (80) from the public internet. `corecompute-lab-lb-web-sg` accepts HTTP (80) **only** from the load balancer security group (`$ASG`), preventing anyone from bypassing the load balancer.

* **Bash (EC2 / Git Bash):**
  ```bash
  ASG=$(aws ec2 create-security-group --group-name corecompute-lab-lb-alb-sg --description "Load balancer" --vpc-id $V --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id $ASG --protocol tcp --port 80 --cidr 0.0.0.0/0

  WSG=$(aws ec2 create-security-group --group-name corecompute-lab-lb-web-sg --description "Web servers" --vpc-id $V --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id $WSG --protocol tcp --port 80 --source-group $ASG
  ```
* **PowerShell (Windows):**
  ```powershell
  $ASG = aws ec2 create-security-group --group-name corecompute-lab-lb-alb-sg --description "Load balancer" --vpc-id $V --query GroupId --output text
  aws ec2 authorize-security-group-ingress --group-id $ASG --protocol tcp --port 80 --cidr 0.0.0.0/0
  $WSG = aws ec2 create-security-group --group-name corecompute-lab-lb-web-sg --description "Web servers" --vpc-id $V --query GroupId --output text
  aws ec2 authorize-security-group-ingress --group-id $WSG --protocol tcp --port 80 --source-group $ASG
  ```

### 3. Create SSM Role & Instance Profile
**What this does:** Attaches `AmazonSSMManagedInstanceCore` to `corecompute-lab-lb-ec2-role` using `trust.json` so AWS Systems Manager can run shell commands on our EC2 servers later without needing SSH keys.

* **Bash (EC2 / Git Bash):**
  ```bash
  aws iam create-role --role-name corecompute-lab-lb-ec2-role --assume-role-policy-document file://trust.json
  aws iam attach-role-policy --role-name corecompute-lab-lb-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam create-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role
  aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role --role-name corecompute-lab-lb-ec2-role
  sleep 10
  ```
* **PowerShell (Windows):**
  ```powershell
  aws iam create-role --role-name corecompute-lab-lb-ec2-role --assume-role-policy-document file://trust.json
  aws iam attach-role-policy --role-name corecompute-lab-lb-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam create-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role
  aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role --role-name corecompute-lab-lb-ec2-role
  Start-Sleep 10
  ```

### 4. Launch Both Web Servers (`web-1` & `web-2`)
**What this does:** Looks up the latest Amazon Linux 2023 AMI from SSM Parameter Store and launches `web-1` (in Subnet A) and `web-2` (in Subnet B). The user-data scripts (`ud1.sh` and `ud2.sh`) automatically install Apache (`httpd`) and create `/`, `/api/`, and `/health.html`.

* **Bash (EC2 / Git Bash):**
  ```bash
  AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
  W1=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SA --security-group-ids $WSG --iam-instance-profile Name=corecompute-lab-lb-ec2-role --user-data file://ud1.sh --tag-specifications "$(T instance corecompute-lab-lb-web-1)" --query Instances[0].InstanceId --output text)
  W2=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SB --security-group-ids $WSG --iam-instance-profile Name=corecompute-lab-lb-ec2-role --user-data file://ud2.sh --tag-specifications "$(T instance corecompute-lab-lb-web-2)" --query Instances[0].InstanceId --output text)
  aws ec2 wait instance-running --instance-ids $W1 $W2
  echo "VPC=$V SA=$SA SB=$SB ASG=$ASG WSG=$WSG W1=$W1 W2=$W2"
  ```
* **PowerShell (Windows):**
  ```powershell
  $AMI = aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text
  $W1 = aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SA --security-group-ids $WSG --iam-instance-profile Name=corecompute-lab-lb-ec2-role --user-data file://ud1.sh --tag-specifications (T instance corecompute-lab-lb-web-1) --query Instances[0].InstanceId --output text
  $W2 = aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SB --security-group-ids $WSG --iam-instance-profile Name=corecompute-lab-lb-ec2-role --user-data file://ud2.sh --tag-specifications (T instance corecompute-lab-lb-web-2) --query Instances[0].InstanceId --output text
  aws ec2 wait instance-running --instance-ids $W1 $W2
  "$V $SA $SB $ASG $WSG $W1 $W2"
  ```

---

## Lab 2: Target Group, Application Load Balancer (ALB) & Listener

**What we are building:** A Layer-7 Application Load Balancer (`corecompute-lab-lb-alb`) listening on HTTP port 80, forwarding traffic to a Target Group (`corecompute-lab-lb-tg-web`) that checks `/health.html` every 15 seconds.

### 1. Create Target Group & Register Both Web Servers
```bash
TW=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-web --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --health-check-interval-seconds 15 --healthy-threshold-count 2 --unhealthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text)
aws elbv2 register-targets --target-group-arn $TW --targets Id=$W1 Id=$W2
```

### 2. Create ALB & HTTP:80 Listener
```bash
ALB=$(aws elbv2 create-load-balancer --name corecompute-lab-lb-alb --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text)
LS=$(aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TW --query Listeners[0].ListenerArn --output text)
DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query LoadBalancers[0].DNSName --output text)
echo "ALB DNS: http://$DNS/"
```

*(Wait 2–3 minutes until both targets show `healthy` in **EC2 → Target groups → corecompute-lab-lb-tg-web**, then test `curl http://$DNS/`).*

---

## Lab 3: Path-Based Routing (`/api/*` & `/maintenance` 503)

**What this step does:** Demonstrates Layer-7 HTTP inspection. The ALB reads the URL path:
- Priority `5`: `/maintenance` returns an immediate static `503 Back soon` without hitting any EC2 server.
- Priority `10`: `/api/*` routes to `corecompute-lab-lb-tg-api`.
- Default: everything else (`/`) goes to `corecompute-lab-lb-tg-web`.

```bash
TA=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-api --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --query TargetGroups[0].TargetGroupArn --output text)
aws elbv2 register-targets --target-group-arn $TA --targets Id=$W1 Id=$W2

aws elbv2 create-rule --listener-arn $LS --priority 10 --conditions Field=path-pattern,Values='/api/*' --actions Type=forward,TargetGroupArn=$TA
aws elbv2 create-rule --listener-arn $LS --priority 5 --conditions Field=path-pattern,Values=/maintenance --actions 'Type=fixed-response,FixedResponseConfig={StatusCode=503,ContentType=text/plain,MessageBody="Back soon"}'
```

**Test all four paths:**
```bash
for p in health.html "" api/ maintenance; do echo "--- /$p"; curl -s -w " [%{http_code}]\n" http://$DNS/$p; done
```

---

## Lab 4: Health Checks & Automatic Failover

**What this step does:** Proves zero-downtime failover. We stop Apache on `web-1` via Systems Manager. After 2 failed health checks (~110s), the ALB marks `web-1` as `unhealthy` and automatically routes 100% of traffic to `web-2`.

### 1. Stop Apache on `web-1` & Watch Traffic Shift to `web-2`
```bash
aws ssm send-command --instance-ids $W1 --document-name AWS-RunShellScript --parameters commands="systemctl stop httpd" --query Command.CommandId --output text
sleep 110
aws elbv2 describe-target-health --target-group-arn $TW --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
for i in 1 2 3 4 5 6; do curl -s http://$DNS/; done
```

### 2. Restart Apache on `web-1` & Confirm Recovery
```bash
aws ssm send-command --instance-ids $W1 --document-name AWS-RunShellScript --parameters commands="systemctl start httpd" --query Command.CommandId --output text
sleep 60
aws elbv2 describe-target-health --target-group-arn $TW --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
```
*(Wait until both targets show `healthy` before starting Lab 5).*

---

## Lab 5: Sticky Sessions & Target Group Attributes

**What this step does:** Enables `lb_cookie` stickiness (300s) on the target group so the ALB sets an `AWSALB` cookie. Requests without a cookie jar alternate between servers; requests with a cookie jar (`-b jar.txt -c jar.txt`) always hit the same server.

```bash
aws elbv2 describe-target-group-attributes --target-group-arn $TW --query "Attributes[?Key=='deregistration_delay.timeout_seconds'||Key=='load_balancing.algorithm.type'].[Key,Value]" --output text
aws elbv2 modify-target-group-attributes --target-group-arn $TW --attributes Key=stickiness.enabled,Value=true Key=stickiness.type,Value=lb_cookie Key=stickiness.lb_cookie.duration_seconds,Value=300
sleep 45

for i in 1 2 3 4 5 6; do curl -s http://$DNS/; done
echo ---
rm -f jar.txt; for i in 1 2 3 4 5 6; do curl -s -b jar.txt -c jar.txt http://$DNS/; done
```

---

## Lab 6: Network Load Balancer (NLB) vs. ALB

**What this step does:** Deploys a Layer-4 Network Load Balancer (`--type network`) listening on TCP port 80. Unlike the ALB, the NLB does not inspect HTTP paths (`/api/` goes to the same default target group).

```bash
TN=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-nlb --protocol TCP --port 80 --vpc-id $V --query TargetGroups[0].TargetGroupArn --output text)
aws elbv2 modify-target-group-attributes --target-group-arn $TN --attributes Key=preserve_client_ip.enabled,Value=false
aws elbv2 register-targets --target-group-arn $TN --targets Id=$W1 Id=$W2

NLB=$(aws elbv2 create-load-balancer --name corecompute-lab-lb-nlb --type network --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text)
aws elbv2 create-listener --load-balancer-arn $NLB --protocol TCP --port 80 --default-actions Type=forward,TargetGroupArn=$TN
NDNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $NLB --query LoadBalancers[0].DNSName --output text)
echo "NLB DNS: http://$NDNS/"
```

**Wait 2–3 minutes for healthy targets, then test:**
```bash
for i in 1 2 3 4 5 6; do curl -s http://$NDNS/; done
curl -s http://$NDNS/api/
```

---

## 🔄 Session Recovery (If EC2 Instance Connect Refreshes)

If your browser terminal disconnects and you lose `$V`, `$W1`, `$TW`, `$DNS`, etc., run this block once to reload all variables from AWS:

```bash
export AWS_DEFAULT_REGION=us-east-1
V=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=corecompute-lab-lb-vpc" --query "Vpcs[0].VpcId" --output text)
IGW=$(aws ec2 describe-internet-gateways --filters "Name=tag:Name,Values=corecompute-lab-lb-igw" --query "InternetGateways[0].InternetGatewayId" --output text)
SA=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=corecompute-lab-lb-subnet-a" --query "Subnets[0].SubnetId" --output text)
SB=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=corecompute-lab-lb-subnet-b" --query "Subnets[0].SubnetId" --output text)
RT=$(aws ec2 describe-route-tables --filters "Name=tag:Name,Values=corecompute-lab-lb-rt" --query "RouteTables[0].RouteTableId" --output text)
ASG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$V" "Name=group-name,Values=corecompute-lab-lb-alb-sg" --query "SecurityGroups[0].GroupId" --output text)
WSG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$V" "Name=group-name,Values=corecompute-lab-lb-web-sg" --query "SecurityGroups[0].GroupId" --output text)
W1=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-lb-web-1" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].InstanceId" --output text)
W2=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-lb-web-2" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].InstanceId" --output text)
TW=$(aws elbv2 describe-target-groups --names corecompute-lab-lb-tg-web --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null)
TA=$(aws elbv2 describe-target-groups --names corecompute-lab-lb-tg-api --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null)
ALB=$(aws elbv2 describe-load-balancers --names corecompute-lab-lb-alb --query "LoadBalancers[0].LoadBalancerArn" --output text 2>/dev/null)
DNS=$(aws elbv2 describe-load-balancers --names corecompute-lab-lb-alb --query "LoadBalancers[0].DNSName" --output text 2>/dev/null)
LS=$(aws elbv2 describe-listeners --load-balancer-arn $ALB --query "Listeners[0].ListenerArn" --output text 2>/dev/null)
TN=$(aws elbv2 describe-target-groups --names corecompute-lab-lb-tg-nlb --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null)
NLB=$(aws elbv2 describe-load-balancers --names corecompute-lab-lb-nlb --query "LoadBalancers[0].LoadBalancerArn" --output text 2>/dev/null)
NDNS=$(aws elbv2 describe-load-balancers --names corecompute-lab-lb-nlb --query "LoadBalancers[0].DNSName" --output text 2>/dev/null)
echo "Reloaded: V=$V | W1=$W1 | W2=$W2 | ALB=$DNS"
```

---

## Lab 8: Clean Up Everything You Created

**What this step does:** Deletes resources in strict dependency order (Load Balancers → Target Groups → EC2 Instances → IAM Role/Profile → Security Groups → Subnets/IGW/Route Table → VPC) so no orphaned billing resources remain.

```bash
# 1. Delete Load Balancers
aws elbv2 delete-load-balancer --load-balancer-arn $ALB
aws elbv2 delete-load-balancer --load-balancer-arn $NLB
sleep 20

# 2. Delete Target Groups
aws elbv2 delete-target-group --target-group-arn $TW
aws elbv2 delete-target-group --target-group-arn $TA
aws elbv2 delete-target-group --target-group-arn $TN

# 3. Terminate Web Servers & Wait
aws ec2 terminate-instances --instance-ids $W1 $W2
aws ec2 wait instance-terminated --instance-ids $W1 $W2

# 4. Clean up IAM Role & Instance Profile
aws iam remove-role-from-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role --role-name corecompute-lab-lb-ec2-role
aws iam delete-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role
aws iam detach-role-policy --role-name corecompute-lab-lb-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam delete-role --role-name corecompute-lab-lb-ec2-role

# 5. Wait for ELB ENIs to release, then delete Security Groups, Subnets, Route Table, IGW, VPC
sleep 30
aws ec2 delete-security-group --group-id $WSG
aws ec2 delete-security-group --group-id $ASG
aws ec2 delete-subnet --subnet-id $SA
aws ec2 delete-subnet --subnet-id $SB
aws ec2 detach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
aws ec2 delete-internet-gateway --internet-gateway-id $IGW
aws ec2 delete-route-table --route-table-id $RT
aws ec2 delete-vpc --vpc-id $V
```
