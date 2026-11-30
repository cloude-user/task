# Module 4.3 (M4-T3): Application Load Balancer (ALB) & Network Load Balancer (NLB)

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** Two `t3.micro` servers, one ALB, and one NLB bill hourly while running. **Always run Lab 8 (Clean Up) the same day.**

> [!TIP]
> **Running in Windows Git Bash?**  
> Git Bash works great! Just run `export MSYS_NO_PATHCONV=1` at the start of your session so Git Bash doesn't rewrite paths like `/api/*` or `/aws/service/...` into `C:/Program Files/Git/...`.  
> **Running on an EC2 Build Instance?**  
> Paste the **Bash** blocks directly — zero extra setup needed!

---

## Lab 1: Build the Baseline (VPC, Subnets, SGs, IAM Role & 2 Web Servers)

### 1. Create VPC, Internet Gateway, Public Subnets & Route Table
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

### 2. Create the Two Security Groups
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

### 3. Create SSM Role, Instance Profile & User-Data Scripts
*(The files `trust.json`, `ud1.sh`, and `ud2.sh` are already saved in this folder, or create them directly below)*:

* **Bash (EC2 / Git Bash):**
  ```bash
  cat << 'EOF' > trust.json
  {"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}
  EOF

  aws iam create-role --role-name corecompute-lab-lb-ec2-role --assume-role-policy-document file://trust.json
  aws iam attach-role-policy --role-name corecompute-lab-lb-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
  aws iam create-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role
  aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-lb-ec2-role --role-name corecompute-lab-lb-ec2-role
  sleep 10

  cat << 'EOF' > ud1.sh
  #!/bin/bash
  dnf install -y httpd
  mkdir -p /var/www/html/api
  echo "Hello from corecompute-lab-lb-web-1" > /var/www/html/index.html
  echo "API response from corecompute-lab-lb-web-1" > /var/www/html/api/index.html
  echo ok > /var/www/html/health.html
  systemctl enable --now httpd
  EOF

  sed 's/web-1/web-2/g' ud1.sh > ud2.sh
  ```

### 4. Launch Both Web Servers (`web-1` & `web-2`)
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

### 1. Create Target Group & Register Targets
* **Bash (EC2 / Git Bash):**
  ```bash
  TW=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-web --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --health-check-interval-seconds 15 --healthy-threshold-count 2 --unhealthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text)
  aws elbv2 register-targets --target-group-arn $TW --targets Id=$W1 Id=$W2
  ```
* **PowerShell (Windows):**
  ```powershell
  $TW = aws elbv2 create-target-group --name corecompute-lab-lb-tg-web --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --health-check-interval-seconds 15 --healthy-threshold-count 2 --unhealthy-threshold-count 2 --query TargetGroups[0].TargetGroupArn --output text
  aws elbv2 register-targets --target-group-arn $TW --targets Id=$W1 Id=$W2
  ```

### 2. Create ALB & HTTP:80 Listener
* **Bash (EC2 / Git Bash):**
  ```bash
  ALB=$(aws elbv2 create-load-balancer --name corecompute-lab-lb-alb --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text)
  LS=$(aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TW --query Listeners[0].ListenerArn --output text)
  DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query LoadBalancers[0].DNSName --output text)
  echo "ALB DNS: http://$DNS/"
  ```
* **PowerShell (Windows):**
  ```powershell
  $ALB = aws elbv2 create-load-balancer --name corecompute-lab-lb-alb --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text
  $LS = aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TW --query Listeners[0].ListenerArn --output text
  $DNS = aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query LoadBalancers[0].DNSName --output text
  $DNS
  ```

*(Wait 2–3 minutes until both targets show `Healthy` in **EC2 → Target groups → corecompute-lab-lb-tg-web**, then test `curl http://$DNS/`).*

---

## Lab 3: Path-Based Routing (`/api/*` & `/maintenance` 503)

### 1. Create API Target Group & Add Listener Rules
* **Bash (EC2 / Git Bash):**
  ```bash
  TA=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-api --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --query TargetGroups[0].TargetGroupArn --output text)
  aws elbv2 register-targets --target-group-arn $TA --targets Id=$W1 Id=$W2

  aws elbv2 create-rule --listener-arn $LS --priority 10 --conditions Field=path-pattern,Values='/api/*' --actions Type=forward,TargetGroupArn=$TA
  aws elbv2 create-rule --listener-arn $LS --priority 5 --conditions Field=path-pattern,Values=/maintenance --actions 'Type=fixed-response,FixedResponseConfig={StatusCode=503,ContentType=text/plain,MessageBody="Back soon"}'
  ```
* **PowerShell (Windows):**
  ```powershell
  $TA = aws elbv2 create-target-group --name corecompute-lab-lb-tg-api --protocol HTTP --port 80 --vpc-id $V --health-check-path /health.html --query TargetGroups[0].TargetGroupArn --output text
  aws elbv2 register-targets --target-group-arn $TA --targets Id=$W1 Id=$W2
  aws elbv2 create-rule --listener-arn $LS --priority 10 --conditions "Field=path-pattern,Values=/api/*" --actions "Type=forward,TargetGroupArn=$TA"
  $fr = 'Type=fixed-response,FixedResponseConfig={StatusCode=503,ContentType=text/plain,MessageBody=Back soon}'
  aws elbv2 create-rule --listener-arn $LS --priority 5 --conditions "Field=path-pattern,Values=/maintenance" --actions $fr
  ```

### 2. Test All Four Paths
* **Bash (EC2 / Git Bash):**
  ```bash
  for p in health.html "" api/ maintenance; do echo "--- /$p"; curl -s -w " [%{http_code}]\n" http://$DNS/$p; done
  ```
* **PowerShell (Windows):**
  ```powershell
  foreach ($p in "health.html","","api/","maintenance") { "--- /$p"; curl.exe -s -w " [%{http_code}]`n" "http://$DNS/$p" }
  ```

---

## Lab 4: Health Checks & Automatic Failover

### 1. Stop Apache on `web-1` via Systems Manager (No SSH Needed)
```bash
aws ssm send-command --instance-ids $W1 --document-name AWS-RunShellScript --parameters commands="systemctl stop httpd" --query Command.CommandId --output text
```

### 2. Wait ~110 Seconds, Check Target Health & Send 6 Requests
* **Bash (EC2 / Git Bash):**
  ```bash
  sleep 110
  aws elbv2 describe-target-health --target-group-arn $TW --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
  for i in 1 2 3 4 5 6; do curl -s http://$DNS/; done
  ```
* **PowerShell (Windows):**
  ```powershell
  Start-Sleep 110
  aws elbv2 describe-target-health --target-group-arn $TW --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
  1..6 | ForEach-Object { curl.exe -s "http://$DNS/" }
  ```
*(All 6 requests go cleanly to `web-2` with zero errors).*

### 3. Restart Apache on `web-1` & Confirm Recovery
* **Bash (EC2 / Git Bash):**
  ```bash
  aws ssm send-command --instance-ids $W1 --document-name AWS-RunShellScript --parameters commands="systemctl start httpd" --query Command.CommandId --output text
  sleep 60
  aws elbv2 describe-target-health --target-group-arn $TW --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output text
  ```
*(Wait until both targets show `healthy` before starting Lab 5).*

---

## Lab 5: Sticky Sessions & Target Group Attributes

### 1. Enable Load-Balancer Cookie Stickiness (300s)
* **Bash (EC2 / Git Bash):**
  ```bash
  aws elbv2 describe-target-group-attributes --target-group-arn $TW --query "Attributes[?Key=='deregistration_delay.timeout_seconds'||Key=='load_balancing.algorithm.type'].[Key,Value]" --output text
  aws elbv2 modify-target-group-attributes --target-group-arn $TW --attributes Key=stickiness.enabled,Value=true Key=stickiness.type,Value=lb_cookie Key=stickiness.lb_cookie.duration_seconds,Value=300
  sleep 45
  ```
* **PowerShell (Windows):**
  ```powershell
  aws elbv2 describe-target-group-attributes --target-group-arn $TW --query "Attributes[?Key==``deregistration_delay.timeout_seconds``||Key==``load_balancing.algorithm.type``].[Key,Value]" --output text
  aws elbv2 modify-target-group-attributes --target-group-arn $TW --attributes Key=stickiness.enabled,Value=true Key=stickiness.type,Value=lb_cookie Key=stickiness.lb_cookie.duration_seconds,Value=300
  Start-Sleep 45
  ```

### 2. Test Without Cookie Jar vs. With Cookie Jar
* **Bash (EC2 / Git Bash):**
  ```bash
  for i in 1 2 3 4 5 6; do curl -s http://$DNS/; done
  echo ---
  rm -f jar.txt; for i in 1 2 3 4 5 6; do curl -s -b jar.txt -c jar.txt http://$DNS/; done
  ```
* **PowerShell (Windows):**
  ```powershell
  1..6 | ForEach-Object { curl.exe -s "http://$DNS/" }
  "---"
  Remove-Item jar.txt -ErrorAction SilentlyContinue; 1..6 | ForEach-Object { curl.exe -s -b jar.txt -c jar.txt "http://$DNS/" }
  ```

---

## Lab 6: Network Load Balancer (NLB) vs. ALB

### 1. Create TCP Target Group & NLB
* **Bash (EC2 / Git Bash):**
  ```bash
  TN=$(aws elbv2 create-target-group --name corecompute-lab-lb-tg-nlb --protocol TCP --port 80 --vpc-id $V --query TargetGroups[0].TargetGroupArn --output text)
  aws elbv2 modify-target-group-attributes --target-group-arn $TN --attributes Key=preserve_client_ip.enabled,Value=false
  aws elbv2 register-targets --target-group-arn $TN --targets Id=$W1 Id=$W2

  NLB=$(aws elbv2 create-load-balancer --name corecompute-lab-lb-nlb --type network --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text)
  aws elbv2 create-listener --load-balancer-arn $NLB --protocol TCP --port 80 --default-actions Type=forward,TargetGroupArn=$TN
  NDNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $NLB --query LoadBalancers[0].DNSName --output text)
  echo "NLB DNS: http://$NDNS/"
  ```
* **PowerShell (Windows):**
  ```powershell
  $TN = aws elbv2 create-target-group --name corecompute-lab-lb-tg-nlb --protocol TCP --port 80 --vpc-id $V --query TargetGroups[0].TargetGroupArn --output text
  aws elbv2 modify-target-group-attributes --target-group-arn $TN --attributes Key=preserve_client_ip.enabled,Value=false
  aws elbv2 register-targets --target-group-arn $TN --targets Id=$W1 Id=$W2
  $NLB = aws elbv2 create-load-balancer --name corecompute-lab-lb-nlb --type network --subnets $SA $SB --security-groups $ASG --query LoadBalancers[0].LoadBalancerArn --output text
  aws elbv2 create-listener --load-balancer-arn $NLB --protocol TCP --port 80 --default-actions Type=forward,TargetGroupArn=$TN
  $NDNS = aws elbv2 describe-load-balancers --load-balancer-arns $NLB --query LoadBalancers[0].DNSName --output text
  ```

### 2. Test NLB (Wait 2–3 Minutes for Healthy Targets)
* **Bash (EC2 / Git Bash):**
  ```bash
  for i in 1 2 3 4 5 6; do curl -s http://$NDNS/; done
  curl -s http://$NDNS/api/
  ```
* **PowerShell (Windows):**
  ```powershell
  1..6 | ForEach-Object { curl.exe -s "http://$NDNS/" }
  curl.exe -s "http://$NDNS/api/"
  ```

---

## Lab 8: Clean Up Everything You Created

> [!IMPORTANT]
> Run this cleanup in order so dependencies (Load Balancers, Target Groups, EC2s, Security Groups, VPC) release cleanly.

* **Bash (EC2 / Git Bash):**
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

  # 5. Wait a moment for ELB ENIs to release, then delete Security Groups, Subnets, Route Table, IGW, VPC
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
* **PowerShell (Windows):**
  ```powershell
  # 1. Delete Load Balancers
  aws elbv2 delete-load-balancer --load-balancer-arn $ALB
  aws elbv2 delete-load-balancer --load-balancer-arn $NLB
  Start-Sleep 20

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

  # 5. Delete Security Groups, Subnets, IGW, Route Table & VPC
  Start-Sleep 30
  aws ec2 delete-security-group --group-id $WSG
  aws ec2 delete-security-group --group-id $ASG
  aws ec2 delete-subnet --subnet-id $SA
  aws ec2 delete-subnet --subnet-id $SB
  aws ec2 detach-internet-gateway --internet-gateway-id $IGW --vpc-id $V
  aws ec2 delete-internet-gateway --internet-gateway-id $IGW
  aws ec2 delete-route-table --route-table-id $RT
  aws ec2 delete-vpc --vpc-id $V
  ```
