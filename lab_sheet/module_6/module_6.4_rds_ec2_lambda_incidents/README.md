# Module 6.4 (M6-T4): RDS Monitoring, EC2 Status Checks, Lambda Timeout & Incident Triage

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** `db.t3.micro` and `t3.micro` bill hourly outside free tier/credits. **Always run Lab 6 (Clean Up) the same day** (RDS is deleted with `--skip-final-snapshot`).

> [!NOTE]
> **Recommended Order:** Start **Lab 2 (RDS creation)** first (~10 minutes to provision), do **Lab 1 (EC2 Status Checks)** while RDS builds, then finish **Lab 2 Monitoring** → **Lab 3** → **Lab 4** → **Lab 5** → **Lab 6**!

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_6/module_6.4_rds_ec2_lambda_incidents

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export ACC=$(aws sts get-caller-identity --query Account --output text)
echo "Account=$ACC"
```

> [!TIP]
> **Session Disconnected?** Reconnect to `ec2-cli`, `cd` back into `module_6.4_rds_ec2_lambda_incidents`, and run `source recover.sh` to reload `$ACC`, `$IID`, `$FN`, and `$TOPIC`!

---

## Lab 2 (Start First): Create a Small MySQL Database (`corecompute-lab-m6-db`)

```bash
aws rds create-db-instance --db-instance-identifier corecompute-lab-m6-db \
  --engine mysql --db-instance-class db.t3.micro --allocated-storage 20 --storage-type gp2 \
  --master-username admin --master-user-password "$(openssl rand -base64 24 | tr -dc A-Za-z0-9 | head -c 20)" \
  --no-publicly-accessible --backup-retention-period 0 --no-multi-az \
  --query DBInstance.DBInstanceStatus --output text
```
*(Prints `creating`. Leave it building and proceed to Lab 1!)*

---

## Lab 1: EC2 Status Checks & System Log

```bash
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
S1=$(aws ec2 describe-subnets --filters Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1a --query "Subnets[0].SubnetId" --output text)

IID=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $S1 \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=corecompute-lab-m6-ec2}]' \
  --query "Instances[0].InstanceId" --output text)
echo "IID=$IID"

aws ec2 wait instance-status-ok --instance-ids $IID
aws ec2 describe-instance-status --instance-ids $IID \
  --query "InstanceStatuses[0].[SystemStatus.Status,InstanceStatus.Status,AttachedEbsStatus.Status]" --output text

aws ec2 get-console-output --instance-id $IID --latest --output text | tail -6
```
*(Console: **EC2 → Instances → `corecompute-lab-m6-ec2` → Status and alarms** tab showing all 3 checks `ok`.)*

---

## Lab 2 (Finish): RDS Status & Monitoring Metrics

```bash
aws rds wait db-instance-available --db-instance-identifier corecompute-lab-m6-db
aws rds describe-db-instances --db-instance-identifier corecompute-lab-m6-db \
  --query "DBInstances[0].[DBInstanceStatus,DBInstanceClass,Engine]" --output text
```
*(Console: **Aurora and RDS → Databases → `corecompute-lab-m6-db` → Monitoring** tab: check `CPUUtilization`, `DatabaseConnections`, `FreeableMemory`, and `FreeStorageSpace`.)*

---

## Lab 3: Break a Hello-World Function on Purpose (Timeout & Fix)

### 1. Deploy `corecompute-lab-m6-slow` with 1-Second Timeout (`slow.py` & `trust.json` are in this folder)
```bash
zip -q slow.zip slow.py
aws iam create-role --role-name corecompute-lab-m6-slow-role --assume-role-policy-document file://trust.json --query Role.RoleName --output text
aws iam attach-role-policy --role-name corecompute-lab-m6-slow-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

FN=corecompute-lab-m6-slow
sleep 10
aws lambda create-function --function-name $FN --runtime python3.13 --handler slow.lambda_handler \
  --role arn:aws:iam::$ACC:role/corecompute-lab-m6-slow-role --timeout 1 --zip-file fileb://slow.zip \
  --query "[FunctionName,Timeout]" --output text
```

### 2. Invoke 5 Times (Observe `Sandbox.Timedout`), Then Fix Timeout to 5 Seconds
```bash
for i in 1 2 3 4 5; do aws lambda invoke --function-name $FN out.json --query "[StatusCode,FunctionError]" --output text; done
cat out.json; echo
sleep 5
aws logs tail /aws/lambda/$FN --since 5m --format short | grep REPORT

# Fix timeout -> 5s and re-invoke
aws lambda update-function-configuration --function-name $FN --timeout 5 --query Timeout --output text
aws lambda wait function-updated --function-name $FN
aws lambda invoke --function-name $FN out.json --log-type Tail --query LogResult --output text | base64 -d
cat out.json; echo
```
*(Console: **Lambda → `corecompute-lab-m6-slow` → Monitor** tab showing `Invocations`, `Duration`, and `Errors`.)*

---

## Lab 4: Practice Incidents (Reference)

| Symptom | First Check | Likely Cause |
| :--- | :--- | :--- |
| 503 after deployment | `describe-target-health` | No registered or healthy targets |
| 502 after release | Target logs & target 5XX count | App crashed, invalid response, or wrong port |
| EC2 instance status check failed | System log (`get-console-output`) | OS fault: boot failure or full disk |
| RDS "Too many connections" | `DatabaseConnections` graph | Too many app connections; add pooling or RDS Proxy |
| Lambda errors after role change | Function log for `AccessDenied` | IAM role lost a required permission |
| Site slow while CPU is normal | Latency per layer (targets first) | Slow database query or downstream dependency |

---

## Lab 5: Challenge — An Alarm on Lambda Errors

```bash
TOPIC=$(aws sns create-topic --name corecompute-lab-m6-ops-alerts --query TopicArn --output text)
aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-m6-slow-errors \
  --namespace AWS/Lambda --metric-name Errors --dimensions Name=FunctionName,Value=$FN \
  --statistic Sum --period 60 --evaluation-periods 1 --threshold 1 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching \
  --alarm-actions $TOPIC

aws lambda update-function-configuration --function-name $FN --timeout 1 --query Timeout --output text
aws lambda wait function-updated --function-name $FN
aws lambda invoke --function-name $FN out.json --query "[StatusCode,FunctionError]" --output text
sleep 90

# Status board: Alarm + EC2 + RDS
aws cloudwatch describe-alarms --alarm-names corecompute-lab-m6-slow-errors --query "MetricAlarms[0].[AlarmName,StateValue]" --output text
aws ec2 describe-instance-status --instance-ids $IID --query "InstanceStatuses[0].[SystemStatus.Status,InstanceStatus.Status,AttachedEbsStatus.Status]" --output text
aws rds describe-db-instances --db-instance-identifier corecompute-lab-m6-db --query "DBInstances[0].[DBInstanceStatus,DBInstanceClass,Engine]" --output text
```

---

## Lab 6: Clean Up

```bash
source recover.sh

aws rds delete-db-instance --db-instance-identifier corecompute-lab-m6-db --skip-final-snapshot --delete-automated-backups --query DBInstance.DBInstanceStatus --output text
aws ec2 terminate-instances --instance-ids $IID --query "TerminatingInstances[0].CurrentState.Name" --output text
aws cloudwatch delete-alarms --alarm-names corecompute-lab-m6-slow-errors
aws sns delete-topic --topic-arn $TOPIC
aws lambda delete-function --function-name $FN
aws logs delete-log-group --log-group-name /aws/lambda/$FN
aws iam detach-role-policy --role-name corecompute-lab-m6-slow-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name corecompute-lab-m6-slow-role

# Verify nothing remains
aws rds describe-db-instances --db-instance-identifier corecompute-lab-m6-db --query "DBInstances[0].DBInstanceStatus" --output text
aws ec2 describe-instances --instance-ids $IID --query "Reservations[0].Instances[0].State.Name" --output text
aws lambda list-functions --query "Functions[?contains(FunctionName,'corecompute-lab-m6')].FunctionName" --output text
aws iam list-roles --query "Roles[?contains(RoleName,'corecompute-lab-m6-slow')].RoleName" --output text
aws cloudwatch describe-alarms --alarm-name-prefix corecompute-lab-m6 --query "MetricAlarms[].AlarmName" --output text
aws sns list-topics --query "Topics[?contains(TopicArn,'corecompute-lab-m6')].TopicArn" --output text
```
