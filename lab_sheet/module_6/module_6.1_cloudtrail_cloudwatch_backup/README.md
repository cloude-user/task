# Module 6.1 (M6-T1): CloudTrail, CloudWatch Alarms, Logs Insights & AWS Backup

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** The `t3.micro` instance costs ~1 cent/hour. Alarms, Lambda, and small logs fit in the Free Tier. **Always run Lab 6 (Clean Up) the same day.**

> [!NOTE]
> **Recommended Order:** Do **Labs 2, 3, and 4 first** so your account generates real management events (`RunInstances`, `CreateFunction`, `CreateTable`, `StartBackupJob`), and then check **Lab 1 (CloudTrail Event History)** ~5 minutes later!

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

**What this step does:** Updates your EC2 control instance, clones the course repository containing `trust.json`, `lambda_function.py`, and `recover.sh`, and disables the AWS CLI pager (`AWS_PAGER=""`) so multi-line scripts never pause on `(END)`.

```bash
sudo yum update -y
sudo yum install python3 python3-pip git -y
git clone https://github.com/cloude-user/task.git
cd ~/task/assignments/module_6/module_6.1_cloudtrail_cloudwatch_backup

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
```

---

## Lab 1: Who Changed It? (CloudTrail Event History)

**What this step does:** Queries AWS CloudTrail Event History (the last 90 days of management API calls, enabled by default for free) filtered to `ReadOnly=false` to audit who created, modified, or deleted resources, when, and from where.

* **Bash (EC2 / Git Bash):**
  ```bash
  aws cloudtrail lookup-events --region us-east-1 \
    --lookup-attributes AttributeKey=ReadOnly,AttributeValue=false \
    --max-results 5 \
    --query "Events[].[EventTime,EventName,Username]" --output table
  ```
* **PowerShell (Windows):**
  ```powershell
  aws cloudtrail lookup-events --region us-east-1 `
    --lookup-attributes AttributeKey=ReadOnly,AttributeValue=false `
    --max-results 5 `
    --query "Events[].[EventTime,EventName,Username]" --output table
  ```
*(Console: **CloudTrail → Event history → Lookup attribute: Read-only = false**).*

---

## Lab 2: A CPU Alarm That Notifies an SNS Topic

**What this step does:** Launches a `t3.micro` EC2 instance (`corecompute-lab-m6-ec2`), creates an SNS alert topic (`corecompute-lab-ops-alerts`), sets a CloudWatch metric alarm (`CPUUtilization > 70%` for 3 out of 3 5-minute periods), and forces an `ALARM` state test to verify the notification action fires.

### 1. Launch `corecompute-lab-m6-ec2`
* **Bash (EC2 / Git Bash):**
  ```bash
  ACC=$(aws sts get-caller-identity --query Account --output text)
  AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
  IID=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=corecompute-lab-m6-ec2}]' --query "Instances[0].InstanceId" --output text)
  echo "Account=$ACC | Instance=$IID"
  ```
* **PowerShell (Windows):**
  ```powershell
  $env:AWS_DEFAULT_REGION = "us-east-1"
  $ACC = aws sts get-caller-identity --query Account --output text
  $AMI = aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text
  $IID = aws ec2 run-instances --image-id $AMI --instance-type t3.micro --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=corecompute-lab-m6-ec2}]" --query "Instances[0].InstanceId" --output text
  $IID
  ```

### 2. Create SNS Topic & CloudWatch CPU Alarm
* **Bash (EC2 / Git Bash):**
  ```bash
  TOPIC=$(aws sns create-topic --name corecompute-lab-ops-alerts --query TopicArn --output text)
  aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-high-cpu \
    --namespace AWS/EC2 --metric-name CPUUtilization \
    --dimensions Name=InstanceId,Value=$IID \
    --statistic Average --period 300 \
    --evaluation-periods 3 --datapoints-to-alarm 3 \
    --threshold 70 --comparison-operator GreaterThanThreshold \
    --alarm-actions $TOPIC
  ```
* **PowerShell (Windows):**
  ```powershell
  $TOPIC = aws sns create-topic --name corecompute-lab-ops-alerts --query TopicArn --output text
  aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-high-cpu `
    --namespace AWS/EC2 --metric-name CPUUtilization `
    --dimensions Name=InstanceId,Value=$IID `
    --statistic Average --period 300 `
    --evaluation-periods 3 --datapoints-to-alarm 3 `
    --threshold 70 --comparison-operator GreaterThanThreshold `
    --alarm-actions $TOPIC
  ```

### 3. *(Optional)* Subscribe Email & Force Alarm State Test
```bash
# Optional: replace with your email and click Confirm subscription in inbox
# aws sns subscribe --topic-arn $TOPIC --protocol email --notification-endpoint you@example.com

aws cloudwatch set-alarm-state --alarm-name corecompute-lab-high-cpu --state-value ALARM --state-reason "lab test"
aws cloudwatch describe-alarms --alarm-names corecompute-lab-high-cpu --query "MetricAlarms[0].StateValue" --output text
sleep 3
aws cloudwatch describe-alarm-history --alarm-name corecompute-lab-high-cpu --history-item-type Action --max-items 3 \
  --query "AlarmHistoryItems[].[Timestamp,HistorySummary]" --output text
```

---

## Lab 3: Logs of a Hello World Lambda Function & Logs Insights

**What this step does:** Deploys `corecompute-lab-m6-hello` (`Python 3.13`), invokes it 5 times with `"world"` and 1 time with `"error"` (which logs an `ERROR` line for Lab 5), sets a 30-day log retention policy (instead of keeping logs forever), and queries `REPORT` durations with CloudWatch Logs Insights.

### 1. Create IAM Role & Deploy Lambda (`trust.json` & `lambda_function.py` are in this folder)
* **Bash (EC2 / Git Bash):**
  ```bash
  aws iam create-role --role-name corecompute-lab-m6-role --assume-role-policy-document file://trust.json --query Role.RoleName --output text
  aws iam attach-role-policy --role-name corecompute-lab-m6-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  zip -q fn.zip lambda_function.py
  sleep 10
  aws lambda create-function --function-name corecompute-lab-m6-hello --runtime python3.13 --handler lambda_function.lambda_handler --role arn:aws:iam::$ACC:role/corecompute-lab-m6-role --zip-file fileb://fn.zip --query "[FunctionName,Runtime,State]" --output text
  ```
* **PowerShell (Windows):**
  ```powershell
  aws iam create-role --role-name corecompute-lab-m6-role --assume-role-policy-document file://trust.json --query Role.RoleName --output text
  aws iam attach-role-policy --role-name corecompute-lab-m6-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  Compress-Archive -Path lambda_function.py -DestinationPath fn.zip -Force
  Start-Sleep 10
  aws lambda create-function --function-name corecompute-lab-m6-hello --runtime python3.13 --handler lambda_function.lambda_handler --role "arn:aws:iam::${ACC}:role/corecompute-lab-m6-role" --zip-file fileb://fn.zip --query "[FunctionName,Runtime,State]" --output text
  ```

### 2. Invoke 6 Times & Set 30-Day Log Retention
* **Bash (EC2 / Git Bash):**
  ```bash
  aws lambda wait function-active --function-name corecompute-lab-m6-hello
  for N in world world world world world error; do
    aws lambda invoke --function-name corecompute-lab-m6-hello --cli-binary-format raw-in-base64-out --payload "{\"name\":\"$N\"}" out.json > /dev/null
    cat out.json; echo
  done
  sleep 8
  aws logs put-retention-policy --log-group-name /aws/lambda/corecompute-lab-m6-hello --retention-in-days 30
  aws logs describe-log-groups --log-group-name-prefix /aws/lambda/corecompute-lab-m6-hello --query "logGroups[0].retentionInDays" --output text
  ```
* **PowerShell (Windows):**
  ```powershell
  aws lambda wait function-active --function-name corecompute-lab-m6-hello
  foreach ($N in "world","world","world","world","world","error") {
    aws lambda invoke --function-name corecompute-lab-m6-hello --cli-binary-format raw-in-base64-out --payload ("{\`"name\`":\`"" + $N + "\`"}") out.json | Out-Null
    Get-Content out.json
  }
  Start-Sleep 8
  aws logs put-retention-policy --log-group-name /aws/lambda/corecompute-lab-m6-hello --retention-in-days 30
  aws logs describe-log-groups --log-group-name-prefix /aws/lambda/corecompute-lab-m6-hello --query "logGroups[0].retentionInDays" --output text
  ```

### 3. Query `REPORT` Durations with Logs Insights
* **Bash (EC2 / Git Bash):**
  ```bash
  Q=$(aws logs start-query --log-group-name /aws/lambda/corecompute-lab-m6-hello \
    --start-time $(( $(date +%s) - 3600 )) --end-time $(( $(date +%s) + 60 )) \
    --query-string 'fields @timestamp, @duration, @requestId | filter @type = "REPORT" | sort @duration desc | limit 10' \
    --query queryId --output text)
  sleep 6
  aws logs get-query-results --query-id $Q --query "results[*][?field!='@ptr'].value" --output text
  aws logs get-query-results --query-id $Q --query status --output text
  ```
* **PowerShell (Windows):**
  ```powershell
  $Q = aws logs start-query --log-group-name /aws/lambda/corecompute-lab-m6-hello `
    --start-time ([int][double]::Parse((Get-Date -UFormat %s)) - 3600) --end-time ([int][double]::Parse((Get-Date -UFormat %s)) + 60) `
    --query-string 'fields @timestamp, @duration, @requestId | filter @type = \"REPORT\" | sort @duration desc | limit 10' `
    --query queryId --output text
  Start-Sleep 6
  aws logs get-query-results --query-id $Q --query "results[*][?field!='@ptr'].value" --output text
  aws logs get-query-results --query-id $Q --query status --output text
  ```

---

## Lab 4: Back Up a One-Item DynamoDB Table with AWS Backup

**What this step does:** Creates a one-item DynamoDB table (`corecompute-lab-m6-table`), verifies AWS Backup DynamoDB opt-in & default role, creates a backup vault (`corecompute-lab-vault`), takes an on-demand backup with a 7-day lifecycle, and lists the completed recovery point.

### 1. Create Table & Insert 1 Item
```bash
aws dynamodb create-table --table-name corecompute-lab-m6-table \
  --attribute-definitions AttributeName=id,AttributeType=S \
  --key-schema AttributeName=id,KeyType=HASH --billing-mode PAY_PER_REQUEST
aws dynamodb wait table-exists --table-name corecompute-lab-m6-table
aws dynamodb put-item --table-name corecompute-lab-m6-table --item '{"id":{"S":"1"},"msg":{"S":"hello"}}'
```

### 2. Verify Backup Settings & Create Vault
```bash
aws backup describe-region-settings --query "ResourceTypeOptInPreference.DynamoDB" --output text
aws iam get-role --role-name AWSBackupDefaultServiceRole --query Role.Arn --output text
aws backup create-backup-vault --backup-vault-name corecompute-lab-vault --query BackupVaultName --output text
```

### 3. Start On-Demand Backup (7-Day Lifecycle) & Wait for `COMPLETED`
* **Bash (EC2 / Git Bash):**
  ```bash
  JOB=$(aws backup start-backup-job --backup-vault-name corecompute-lab-vault \
    --resource-arn arn:aws:dynamodb:us-east-1:$ACC:table/corecompute-lab-m6-table \
    --iam-role-arn arn:aws:iam::$ACC:role/service-role/AWSBackupDefaultServiceRole \
    --lifecycle DeleteAfterDays=7 --query BackupJobId --output text)
  for i in $(seq 40); do
    S=$(aws backup describe-backup-job --backup-job-id $JOB --query State --output text); echo $S
    case $S in COMPLETED|FAILED|EXPIRED|ABORTED) break;; esac
    sleep 15
  done
  ```
* **PowerShell (Windows):**
  ```powershell
  $JOB = aws backup start-backup-job --backup-vault-name corecompute-lab-vault `
    --resource-arn "arn:aws:dynamodb:us-east-1:${ACC}:table/corecompute-lab-m6-table" `
    --iam-role-arn "arn:aws:iam::${ACC}:role/service-role/AWSBackupDefaultServiceRole" `
    --lifecycle DeleteAfterDays=7 --query BackupJobId --output text
  for ($i = 0; $i -lt 40; $i++) {
    $S = aws backup describe-backup-job --backup-job-id $JOB --query State --output text; $S
    if ($S -in "COMPLETED","FAILED","EXPIRED","ABORTED") { break }
    Start-Sleep 15
  }
  ```

### 4. List Recovery Point
```bash
aws backup list-recovery-points-by-backup-vault --backup-vault-name corecompute-lab-vault --output table \
  --query "RecoveryPoints[?contains(ResourceArn,'corecompute-lab-m6-table')].[Status,CreationDate,CalculatedLifecycle.DeleteAt]"
```

---

## Lab 5: Challenge — Alarm on `ERROR` Lines in Logs

**What this step does:** Creates a CloudWatch Logs metric filter (`ERROR` → `CoreComputeLab/HelloErrors`), attaches an alarm (`>= 1` within 5 minutes, treating missing data as `notBreaching`), and invokes the Lambda with `{"name":"error"}` to trigger `ALARM`.

* **Bash (EC2 / Git Bash):**
  ```bash
  aws logs put-metric-filter --log-group-name /aws/lambda/corecompute-lab-m6-hello \
    --filter-name corecompute-lab-errors --filter-pattern ERROR \
    --metric-transformations metricName=HelloErrors,metricNamespace=CoreComputeLab,metricValue=1,defaultValue=0

  aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-hello-errors \
    --namespace CoreComputeLab --metric-name HelloErrors --statistic Sum --period 300 \
    --evaluation-periods 1 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold \
    --treat-missing-data notBreaching --alarm-actions $TOPIC

  sleep 5
  aws lambda invoke --function-name corecompute-lab-m6-hello --cli-binary-format raw-in-base64-out --payload '{"name":"error"}' out.json
  aws cloudwatch describe-alarms --alarm-names corecompute-lab-hello-errors --query "MetricAlarms[0].StateValue" --output text
  ```
* **PowerShell (Windows):**
  ```powershell
  aws logs put-metric-filter --log-group-name /aws/lambda/corecompute-lab-m6-hello `
    --filter-name corecompute-lab-errors --filter-pattern ERROR `
    --metric-transformations metricName=HelloErrors,metricNamespace=CoreComputeLab,metricValue=1,defaultValue=0
  aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-hello-errors `
    --namespace CoreComputeLab --metric-name HelloErrors --statistic Sum --period 300 `
    --evaluation-periods 1 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold `
    --treat-missing-data notBreaching --alarm-actions $TOPIC
  Start-Sleep 5
  aws lambda invoke --function-name corecompute-lab-m6-hello --cli-binary-format raw-in-base64-out --payload '{\"name\":\"error\"}' out.json
  aws cloudwatch describe-alarms --alarm-names corecompute-lab-hello-errors --query "MetricAlarms[0].StateValue" --output text
  ```

---

## Lab 6: Clean Up Everything You Created

**What this step does:** Looks up all resources by name (so it works even after a terminal reconnect) and deletes alarms, SNS topic, Lambda function, log group, IAM role, backup recovery points + vault, DynamoDB table, and EC2 instance.

### 1. Delete All Resources
* **Bash (EC2 / Git Bash):**
  ```bash
  export AWS_DEFAULT_REGION=us-east-1
  export AWS_PAGER=""
  ACC=$(aws sts get-caller-identity --query Account --output text)

  aws cloudwatch delete-alarms --alarm-names corecompute-lab-high-cpu corecompute-lab-hello-errors
  aws sns delete-topic --topic-arn arn:aws:sns:us-east-1:$ACC:corecompute-lab-ops-alerts
  aws lambda delete-function --function-name corecompute-lab-m6-hello
  aws logs delete-log-group --log-group-name /aws/lambda/corecompute-lab-m6-hello
  aws iam detach-role-policy --role-name corecompute-lab-m6-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  aws iam delete-role --role-name corecompute-lab-m6-role

  RP=$(aws backup list-recovery-points-by-backup-vault --backup-vault-name corecompute-lab-vault --query "RecoveryPoints[].RecoveryPointArn" --output text)
  for R in $RP; do aws backup delete-recovery-point --backup-vault-name corecompute-lab-vault --recovery-point-arn $R; done
  aws dynamodb delete-table --table-name corecompute-lab-m6-table

  ID=$(aws ec2 describe-instances --filters Name=tag:Name,Values=corecompute-lab-m6-ec2 Name=instance-state-name,Values=running,pending,stopped --query "Reservations[].Instances[].InstanceId" --output text)
  aws ec2 terminate-instances --instance-ids $ID --query "TerminatingInstances[].CurrentState.Name" --output text
  sleep 20
  aws backup delete-backup-vault --backup-vault-name corecompute-lab-vault
  ```
* **PowerShell (Windows):**
  ```powershell
  $env:AWS_DEFAULT_REGION = "us-east-1"
  $ACC = aws sts get-caller-identity --query Account --output text
  aws cloudwatch delete-alarms --alarm-names corecompute-lab-high-cpu corecompute-lab-hello-errors
  aws sns delete-topic --topic-arn "arn:aws:sns:us-east-1:${ACC}:corecompute-lab-ops-alerts"
  aws lambda delete-function --function-name corecompute-lab-m6-hello
  aws logs delete-log-group --log-group-name /aws/lambda/corecompute-lab-m6-hello
  aws iam detach-role-policy --role-name corecompute-lab-m6-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  aws iam delete-role --role-name corecompute-lab-m6-role
  $RP = aws backup list-recovery-points-by-backup-vault --backup-vault-name corecompute-lab-vault --query "RecoveryPoints[].RecoveryPointArn" --output text
  foreach ($R in $RP -split "\s+") { if ($R) { aws backup delete-recovery-point --backup-vault-name corecompute-lab-vault --recovery-point-arn $R } }
  aws dynamodb delete-table --table-name corecompute-lab-m6-table
  $ID = aws ec2 describe-instances --filters Name=tag:Name,Values=corecompute-lab-m6-ec2 Name=instance-state-name,Values=running,pending,stopped --query "Reservations[].Instances[].InstanceId" --output text
  aws ec2 terminate-instances --instance-ids $ID --query "TerminatingInstances[].CurrentState.Name" --output text
  Start-Sleep 20
  aws backup delete-backup-vault --backup-vault-name corecompute-lab-vault
  ```

### 2. Verify Nothing Remains
```bash
aws cloudwatch describe-alarms --alarm-name-prefix corecompute-lab --query "MetricAlarms[].AlarmName" --output text
aws lambda list-functions --query "Functions[?contains(FunctionName,'corecompute-lab')].FunctionName" --output text
aws dynamodb list-tables --query "TableNames[?contains(@,'corecompute-lab')]" --output text
aws backup list-backup-vaults --query "BackupVaultList[?contains(BackupVaultName,'corecompute-lab')].BackupVaultName" --output text
aws ec2 describe-instances --filters Name=tag:Name,Values=corecompute-lab-m6-ec2 --query "Reservations[].Instances[].State.Name" --output text
```
