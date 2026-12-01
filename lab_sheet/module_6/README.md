# Module 6: AWS SysOps Administrator (Monitoring, Auditing & Backup)

**Trainer:** Sundeep Hiremat  
**Center:** TASK Nalgonda  
**Course:** Cloud Software Developer

---

## 🛠️ Step 0: One-Time EC2 Control Instance Setup

1. Launch (or reuse) your **`t2.micro` / `t3.micro` Amazon Linux 2023** EC2 instance with an **IAM Role** (`AdministratorAccess`).
2. Connect via **EC2 Instance Connect** and run:
   ```bash
   sudo yum update -y
   sudo yum install python3 python3-pip git -y
   git clone https://github.com/cloude-user/task.git
   export AWS_DEFAULT_REGION=us-east-1
   export AWS_PAGER=""
   ```

> [!TIP]
> **If EC2 Instance Connect Disconnects Mid-Lab:**  
> Reconnect, `cd` back into your lab folder (`module_6.1_cloudtrail_cloudwatch_backup`), and run `source recover.sh` — it automatically restores `$ACC`, `$IID`, `$TOPIC`, etc.!

---

## 📚 Module 6 Lab Index

| Lab | Topic | Guide Link |
| :--- | :--- | :--- |
| **Module 6.1 (M6-T1)** | CloudTrail, CloudWatch Alarms & SNS, Logs Insights, AWS Backup & ERROR Filter | [module_6.1_cloudtrail_cloudwatch_backup/README.md](module_6.1_cloudtrail_cloudwatch_backup/README.md) |
