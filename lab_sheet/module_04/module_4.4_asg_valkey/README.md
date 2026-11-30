# Module 4.4 (M4-T4): Auto Scaling Group, Target Tracking & Multi-AZ Valkey Cache

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** The ElastiCache Valkey cluster, ALB, and up to 4 EC2 instances bill hourly while running. **Always run Lab 8 (Clean Up) the same day.**

> [!TIP]
> **Running in Windows Git Bash?**  
> Run `export MSYS_NO_PATHCONV=1` at the start of your session so Git Bash does not rewrite paths like `/aws/service/...` or `/health.html`.  
> Also, helper files (`trust.json`, `asud.sh`, `c.py`) are already saved in this directory!

---

## Lab 1: Build the Baseline (VPC, 3 Security Groups & IAM Role)

### 1. Create VPC (`10.40.0.0/16`), IGW, 2 Subnets & Route Table
* **Bash (EC2 / Git Bash):**
  ```bash
  export MSYS_NO_PATHCONV=1
  export AWS_DEFAULT_REGION=us-east-1
  T(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$2}]"; }

  V=$(aws ec2 create-vpc --cidr-block 10.40.0.0/16 --tag-specifications "$(T vpc corecompute-lab-as-vpc)" --query Vpc.VpcId --output text)
  aws ec2 modify-vpc-attribute --vpc-id $V --enable-dns-hostnames

  IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(T internet-gateway corecompute-lab-as-igw)" --query InternetGateway.InternetGatewayId --output text)
  aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $V

  SA=$(aws ec2 create-subnet --vpc-id $V --cidr-block 10.40.1.0/24 --availability-zone us-east-1a --tag-specifications "$(T subnet corecompute-lab-as-subnet-a)" --query Subnet.SubnetId --output text)
  SB=$(aws ec2 create-subnet --vpc-id $V --cidr-block 10.40.2.0/24 --availability-zone us-east-1b --tag-specifications "$(T subnet corecompute-lab-as-subnet-b)" --query Subnet.SubnetId --output text)
  for s in $SA $SB; do aws ec2 modify-subnet-attribute --subnet-id $s --map-public-ip-on-launch; done

  RT=$(aws ec2 create-route-table --vpc-id $V --tag-specifications "$(T route-table corecompute-lab-as-rt)" --query RouteTable.RouteTableId --output text)
  aws ec2 create-route --route-table-id $RT --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
  for s in $SA $SB; do aws ec2 associate-route-table --route-table-id $RT --subnet-id $s; done
  ```
* **PowerShell (Windows):**
  ```powershell
  $env:AWS_DEFAULT_REGION = "us-east-1"
  function T($r,$n){ "ResourceType=$r,Tags=[{Key=Name,Value=$n}]" }
  $V = aws ec2 create-vpc --cidr-block 10.40.0.0/16 --tag-specifications (T vpc corecompute-lab-as-vpc) --query Vpc.VpcId --output text
  aws ec2 modify-vpc-attribute --vpc-id $V --enable-dns-hostnames
  $IGW = aws ec2 create-internet-gateway --tag-specifications (T internet-gateway corecompute-lab-as-igw) --query InternetGateway.InternetGatewayId --output text
  aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
  $SA = aws ec2 create-subnet --vpc-id $V --cidr-block 10.40.1.0/24 --availability-zone us-east-1a --tag-specifications (T subnet corecompute-lab-as-subnet-a) --query Subnet.SubnetId --output text
  $SB = aws ec2 create-subnet --vpc-id $V --cidr-block 10.40.2.0/24 --availability-zone us-east-1b --tag-specifications (T subnet corecompute-lab-as-subnet-b) --query Subnet.SubnetId --output text
  foreach ($s in $SA,$SB) { aws ec2 modify-subnet-attribute --subnet-id $s --map-public-ip-on-launch }
  $RT = aws ec2 create-route-table --vpc-id $V --tag-specifications (T route-table corecompute-lab-as-rt) --query RouteTable.RouteTableId --output text
  aws ec2 create-route --route-table-id $RT --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
  foreach ($s in $SA,$SB) { aws ec2 associate-route-table --route-table-id $RT --subnet-id $s }
  ```

### 2. Create the Three Layered Security Groups (`alb-sg`, `web-sg`, `cache-sg`)
* **Bash (EC2 / Git Bash):**
  ```bash
  ASG=$(aws ec2 create-security-group --group-name corecompute-lab-as-alb-sg --description alb --vpc-id $V --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id $ASG --protocol tcp --port 80 --cidr 0.0.0.0/0

  WSG=$(aws ec2 create-security-group --group-name corecompute-lab-as-web-sg --description web --vpc-id $V --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id $WSG --protocol tcp --port 80 --source-group $ASG

  CSG=$(aws ec2 create-security-group --group-name corecompute-lab-as-cache-sg --description cache --vpc-id $V --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id $CSG --protocol tcp --port 6379 --source-group $WSG
  ```
* **PowerShell (Windows):**
  ```powershell
  $ASG = aws ec2 create-security-group --group-name corecompute-lab-as-alb-sg --description alb --vpc-id $V --query GroupId --output text
  aws ec2 authorize-security-group-ingress --group-id $ASG --protocol tcp --port 80 --cidr 0.0.0.0/0
  $WSG = aws ec2 create-security-group --group-name corecompute-lab-as-web-sg --description web --vpc-id $V --query GroupId --output text
  aws ec2 authorize-security-group-ingress --group-id $WSG --protocol tcp --port 80 --source-group $ASG
  $CSG = aws ec2 create-security-group --group-name corecompute-lab-as-cache-sg --description cache --vpc-id $V --query GroupId --output text
  aws ec2 authorize-security-group-ingress --group-id $CSG --protocol tcp --port 6379 --source-group $WSG
  ```

### 3. Create IAM Role & Instance Profile (`corecompute-lab-as-ec2-role`)
* **Bash (EC2 / Git Bash):**
  ```bash
  aws iam create-role --role-name corecompute-lab-as-ec2-role --assume-role-policy-document file://trust.json
  aws iam attach-role-policy --role-name corecompute-lab-as-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam create-instance-profile --instance-profile-name corecompute-lab-as-ec2-role
  aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-as-ec2-role --role-name corecompute-lab-as-ec2-role
  sleep 10
  ```
* **PowerShell (Windows):**
  ```powershell
  aws iam create-role --role-name corecompute-lab-as-ec2-role --assume-role-policy-document file://trust.json
  aws iam attach-role-policy --role-name corecompute-lab-as-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam create-instance-profile --instance-profile-name corecompute-lab-as-ec2-role
  aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-as-ec2-role --role-name corecompute-lab-as-ec2-role
  Start-Sleep 10
  ```

---

## Lab 2: Launch Template, Load Balancer & Auto Scaling Group

### 1. Create Launch Template, Target Group, ALB & Listener
*(Ensure `asud.sh` has Unix LF line endings — the file in this folder already does!)*

* **Bash (EC2 / Git Bash):**
  ```bash
  AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
  UD=$(base64 -w0 asud.sh)
  TG=$(aws elbv2 create-target-group --name corecompute-lab-as-tg --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --health-check-interval-seconds 15 --healthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text)

  aws ec2 create-launch-template --launch-template-name corecompute-lab-as-lt --launch-template-data "{\"ImageId\":\"$AMI\",\"InstanceType\":\"t3.micro\",\"SecurityGroupIds\":[\"$WSG\"],\"IamInstanceProfile\":{\"Name\":\"corecompute-lab-as-ec2-role\"},\"UserData\":\"$UD\"}"

  ALB=$(aws elbv2 create-load-balancer --name corecompute-lab-as-alb --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text)
  aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TG
  DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query LoadBalancers[0].DNSName --output text)
  echo "ALB DNS: http://$DNS/"
  ```
* **PowerShell (Windows):**
  ```powershell
  $AMI = aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text
  $UD = [Convert]::ToBase64String([IO.File]::ReadAllBytes("asud.sh"))
  $TG = aws elbv2 create-target-group --name corecompute-lab-as-tg --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --health-check-interval-seconds 15 --healthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text
  $ltd = @{ImageId=$AMI;InstanceType="t3.micro";SecurityGroupIds=@($WSG);IamInstanceProfile=@{Name="corecompute-lab-as-ec2-role"};UserData=$UD} | ConvertTo-Json -Compress
  $ltd | Out-File -Encoding ascii lt.json
  aws ec2 create-launch-template --launch-template-name corecompute-lab-as-lt --launch-template-data file://lt.json
  $ALB = aws elbv2 create-load-balancer --name corecompute-lab-as-alb --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text
  aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TG
  $DNS = aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query LoadBalancers[0].DNSName --output text
  ```

### 2. Create Auto Scaling Group (Min 2, Desired 2, Max 4) & Verify
* **Bash (EC2 / Git Bash):**
  ```bash
  aws autoscaling create-auto-scaling-group --auto-scaling-group-name corecompute-lab-as-asg --launch-template LaunchTemplateName=corecompute-lab-as-lt,Version='$Latest' --min-size 2 --max-size 4 --desired-capacity 2 --vpc-zone-identifier "$SA,$SB" --target-group-arns $TG --health-check-type ELB --health-check-grace-period 120
  ```
* **PowerShell (Windows):**
  ```powershell
  aws autoscaling create-auto-scaling-group --auto-scaling-group-name corecompute-lab-as-asg --launch-template "LaunchTemplateName=corecompute-lab-as-lt,Version=`$Latest" --min-size 2 --max-size 4 --desired-capacity 2 --vpc-zone-identifier "$SA,$SB" --target-group-arns $TG --health-check-type ELB --health-check-grace-period 120
  ```

*(Wait ~3 minutes, then check target health and test)*:
```bash
aws elbv2 describe-target-health --target-group-arn $TG --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
for i in 1 2 3 4; do curl -s http://$DNS/; done
```

---

## Lab 3: Target Tracking Policy & CPU Load Test

### 1. Attach 50% CPU Target Tracking Policy
* **Bash (EC2 / Git Bash):**
  ```bash
  aws autoscaling put-scaling-policy --auto-scaling-group-name corecompute-lab-as-asg --policy-name corecompute-lab-as-cpu50 --policy-type TargetTrackingScaling --target-tracking-configuration '{"PredefinedMetricSpecification":{"PredefinedMetricType":"ASGAverageCPUUtilization"},"TargetValue":50.0}'
  ```
* **PowerShell (Windows):**
  ```powershell
  $cfg = '{"PredefinedMetricSpecification":{"PredefinedMetricType":"ASGAverageCPUUtilization"},"TargetValue":50.0}'
  $cfg | Out-File -Encoding ascii tt.json
  aws autoscaling put-scaling-policy --auto-scaling-group-name corecompute-lab-as-asg --policy-name corecompute-lab-as-cpu50 --policy-type TargetTrackingScaling --target-tracking-configuration file://tt.json
  ```

### 2. Trigger 15-Minute CPU Load via Systems Manager
* **Bash (EC2 / Git Bash):**
  ```bash
  IDS=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names corecompute-lab-as-asg --query 'AutoScalingGroups[0].Instances[].InstanceId' --output text)
  aws ssm send-command --document-name AWS-RunShellScript --instance-ids $IDS --parameters 'commands=["for i in 1 2; do nohup timeout 900 yes > /dev/null 2>&1 & done"]'
  date -u +%T
  ```
* **PowerShell (Windows):**
  ```powershell
  $IDS = (aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names corecompute-lab-as-asg --query "AutoScalingGroups[0].Instances[].InstanceId" --output text).Split()
  $p = '{"commands":["for i in 1 2; do nohup timeout 900 yes > /dev/null 2>&1 & done"]}'
  $p | Out-File -Encoding ascii load.json
  aws ssm send-command --document-name AWS-RunShellScript --instance-ids $IDS --parameters file://load.json
  (Get-Date).ToUniversalTime().ToString("HH:mm:ss")
  ```
*(Wait ~6 minutes and check **EC2 → Auto Scaling groups → corecompute-lab-as-asg → Activity** to watch desired capacity scale from 2 to 4).*

---

## Lab 4: Create a Multi-AZ Valkey Cache (`cache.t4g.micro`)

### 1. Create Subnet Group & Replication Group (Takes ~6–8 Minutes)
```bash
aws elasticache create-cache-subnet-group --cache-subnet-group-name corecompute-lab-as-subnets --cache-subnet-group-description lab --subnet-ids $SA $SB
aws elasticache create-replication-group --replication-group-id corecompute-lab-cache --replication-group-description corecompute-lab-cache --engine valkey --cache-node-type cache.t4g.micro --num-cache-clusters 2 --automatic-failover-enabled --multi-az-enabled --no-transit-encryption-enabled --cache-subnet-group-name corecompute-lab-as-subnets --security-group-ids $CSG
```

### 2. Check Status Until `available`
```bash
aws elasticache describe-replication-groups --replication-group-id corecompute-lab-cache --query "ReplicationGroups[0].[Status,NodeGroups[0].PrimaryEndpoint.Address]" --output text
```

---

## Lab 5: Cache-Aside Test (Miss vs. Hit)

*(Uses `c.py` saved in this folder, pushed and executed on a web server via SSM).*

* **Bash (EC2 / Git Bash):**
  ```bash
  EP=$(aws elasticache describe-replication-groups --replication-group-id corecompute-lab-cache --query "ReplicationGroups[0].NodeGroups[0].PrimaryEndpoint.Address" --output text)
  W=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names corecompute-lab-as-asg --query "AutoScalingGroups[0].Instances[0].InstanceId" --output text)

  run() {
    B=$(base64 -w0 c.py)
    python3 -c "import json,sys;print(json.dumps({'commands':['echo %s | base64 -d > /tmp/c.py'%sys.argv[1],'python3 /tmp/c.py %s %s'%(sys.argv[2],sys.argv[3])]}))" "$B" $EP $1 > p.json
    CID=$(aws ssm send-command --instance-ids $W --document-name AWS-RunShellScript --parameters file://p.json --query Command.CommandId --output text)
    sleep 8
    aws ssm get-command-invocation --command-id $CID --instance-id $W --query StandardOutputContent --output text
  }

  run aside
  run aside
  ```
* **PowerShell (Windows):**
  ```powershell
  $EP = aws elasticache describe-replication-groups --replication-group-id corecompute-lab-cache --query "ReplicationGroups[0].NodeGroups[0].PrimaryEndpoint.Address" --output text
  $W = aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names corecompute-lab-as-asg --query "AutoScalingGroups[0].Instances[0].InstanceId" --output text
  function Run($mode) {
    $B = [Convert]::ToBase64String([IO.File]::ReadAllBytes("c.py"))
    $o = @{commands=@("echo $B | base64 -d > /tmp/c.py","python3 /tmp/c.py $EP $mode")} | ConvertTo-Json -Compress
    $o | Out-File -Encoding ascii p.json
    $CID = aws ssm send-command --instance-ids $W --document-name AWS-RunShellScript --parameters file://p.json --query Command.CommandId --output text
    Start-Sleep 8
    aws ssm get-command-invocation --command-id $CID --instance-id $W --query StandardOutputContent --output text
  }
  Run aside
  Run aside
  ```

---

## Lab 6: Cache Failover

* **Bash (EC2 / Git Bash):**
  ```bash
  R(){ aws elasticache describe-replication-groups --replication-group-id corecompute-lab-cache --query "ReplicationGroups[0].NodeGroups[0].NodeGroupMembers[].[CacheClusterId,CurrentRole]" --output text; }
  run set
  R
  aws elasticache test-failover --replication-group-id corecompute-lab-cache --node-group-id 0001
  sleep 70
  R
  run get
  ```
* **PowerShell (Windows):**
  ```powershell
  function R { aws elasticache describe-replication-groups --replication-group-id corecompute-lab-cache --query "ReplicationGroups[0].NodeGroups[0].NodeGroupMembers[].[CacheClusterId,CurrentRole]" --output text }
  Run set
  R
  aws elasticache test-failover --replication-group-id corecompute-lab-cache --node-group-id 0001
  Start-Sleep 70
  R
  Run get
  ```

---

## Lab 7: Optional Challenges *(Not Run in This Sheet)*
- **A: Scheduled action:** Scale to 3 at a scheduled time, then back to 2.
- **B: Self-healing:** Manually terminate one EC2 instance and watch ASG replace it.
- **C: Instance refresh:** Update Launch Template and roll out via Instance Refresh.

---

## Lab 8: Clean Up Everything You Created

> [!IMPORTANT]
> Run these steps in order so Valkey ENIs, ALB ENIs, and ASG instances terminate cleanly before deleting the Security Groups and VPC.

* **Bash (EC2 / Git Bash):**
  ```bash
  # 1. Delete Valkey Replication Group (and wait for it to finish deleting)
  aws elasticache delete-replication-group --replication-group-id corecompute-lab-cache

  # 2. Delete Auto Scaling Group (forces termination of all EC2 instances)
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name corecompute-lab-as-asg --force-delete

  # 3. Delete ALB, Target Group, and Launch Template
  aws elbv2 delete-load-balancer --load-balancer-arn $ALB
  sleep 20
  aws elbv2 delete-target-group --target-group-arn $TG
  aws ec2 delete-launch-template --launch-template-name corecompute-lab-as-lt

  # 4. Clean up IAM Role & Instance Profile
  aws iam remove-role-from-instance-profile --instance-profile-name corecompute-lab-as-ec2-role --role-name corecompute-lab-as-ec2-role
  aws iam delete-instance-profile --instance-profile-name corecompute-lab-as-ec2-role
  aws iam detach-role-policy --role-name corecompute-lab-as-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam delete-role --role-name corecompute-lab-as-ec2-role

  # 5. Wait for Valkey cache to finish deleting (~3-5 mins), then delete Subnet Group, SGs & VPC
  aws elasticache wait replication-group-deleted --replication-group-id corecompute-lab-cache 2>/dev/null || sleep 180
  aws elasticache delete-cache-subnet-group --cache-subnet-group-name corecompute-lab-as-subnets

  aws ec2 delete-security-group --group-id $CSG
  aws ec2 delete-security-group --group-id $WSG
  aws ec2 delete-security-group --group-id $ASG
  aws ec2 delete-subnet --subnet-id $SA
  aws ec2 delete-subnet --subnet-id $SB
  aws ec2 detach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
  aws ec2 delete-internet-gateway --internet-gateway-id $IGW
  aws ec2 delete-route-table --route-table-id $RT
  aws ec2 delete-vpc --vpc-id $V
  ```
* **PowerShell (Windows):**
  ```powershell
  # 1. Delete Valkey Replication Group
  aws elasticache delete-replication-group --replication-group-id corecompute-lab-cache

  # 2. Delete Auto Scaling Group (forces termination of all EC2 instances)
  aws autoscaling delete-auto-scaling-group --auto-scaling-group-name corecompute-lab-as-asg --force-delete

  # 3. Delete ALB, Target Group, and Launch Template
  aws elbv2 delete-load-balancer --load-balancer-arn $ALB
  Start-Sleep 20
  aws elbv2 delete-target-group --target-group-arn $TG
  aws ec2 delete-launch-template --launch-template-name corecompute-lab-as-lt

  # 4. Clean up IAM Role & Instance Profile
  aws iam remove-role-from-instance-profile --instance-profile-name corecompute-lab-as-ec2-role --role-name corecompute-lab-as-ec2-role
  aws iam delete-instance-profile --instance-profile-name corecompute-lab-as-ec2-role
  aws iam detach-role-policy --role-name corecompute-lab-as-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam delete-role --role-name corecompute-lab-as-ec2-role

  # 5. Wait for Valkey cache deletion (~3 mins), then delete Subnet Group, SGs & VPC
  Start-Sleep 180
  aws elasticache delete-cache-subnet-group --cache-subnet-group-name corecompute-lab-as-subnets

  aws ec2 delete-security-group --group-id $CSG
  aws ec2 delete-security-group --group-id $WSG
  aws ec2 delete-security-group --group-id $ASG
  aws ec2 delete-subnet --subnet-id $SA
  aws ec2 delete-subnet --subnet-id $SB
  aws ec2 detach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
  aws ec2 delete-internet-gateway --internet-gateway-id $IGW
  aws ec2 delete-route-table --route-table-id $RT
  aws ec2 delete-vpc --vpc-id $V
  ```
