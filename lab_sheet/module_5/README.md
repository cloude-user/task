# Module 5: AWS Developer (CLI, SDK, Serverless, Messaging & NoSQL)

**Trainer:** Sundeep Hiremat  
**Center:** TASK Nalgonda  
**Course:** Cloud Software Developer (AWS DVA-C02)

---

## 🛠️ Step 0: One-Time Environment Setup (No CloudShell Required)

Since AWS CloudShell may not be enabled in your lab account, choose **either** of the two setups below:

### Option A: EC2 Instance Connect (Recommended — Browser Linux Terminal)
1. Launch a free-tier **`t2.micro` / `t3.micro` Amazon Linux 2023** EC2 instance.
2. Attach an **IAM Role** with `AdministratorAccess` (or S3, Lambda, SQS, SNS, DynamoDB, ElastiCache, IAM permissions).
3. Click **Connect → EC2 Instance Connect** to open a Linux Bash terminal in your browser.
4. Run this one-time setup script to install tools, `boto3`, and clone the course repository:
   ```bash
   # 1. Update OS and install Python 3, pip, and Git
   sudo yum update -y
   sudo yum install python3 python3-pip git -y

   # 2. Install AWS Python SDK (boto3) and Valkey client
   pip3 install boto3 valkey

   # 3. Clone the course repository
   git clone https://github.com/cloude-user/task.git

   # 4. Verify AWS CLI identity
   export AWS_DEFAULT_REGION=us-east-1
   aws sts get-caller-identity
   ```

> [!TIP]
> **If EC2 Instance Connect Disconnects Mid-Lab:**  
> Reconnect, `cd` back into your lab folder (`module_5.1...`, `5.2...`, or `5.3...`), and run `source recover.sh` — it automatically restores all your AWS variables (`$BUCKET`, `$Q`, `$DLQ`, `$T`, `$VPC`, `$EP`, etc.)!

### Option B: Windows Local Laptop (PowerShell or Git Bash)
1. **Install AWS CLI v2 & `boto3`:**
   ```powershell
   winget install -e --id Amazon.AWSCLI
   pip install boto3
   ```
2. **Authenticate (`aws configure`):**
   - In AWS Console: **IAM → Users → Security credentials → Create access key (CLI)**.
   - Run `aws configure` and enter Access Key ID, Secret Access Key, Region (`us-east-1`), and Output (`json`).
   - *(If using **Git Bash**, also run `export MSYS_NO_PATHCONV=1` before running AWS CLI commands).*

---

## 📚 Module 5 Lab Index

| Lab | Topic | Guide Link |
| :--- | :--- | :--- |
| **Module 5.1 (M5-T1)** | AWS CLI, Credential Chain, Python `boto3`, & Lambda X-Ray Tracing | [module_5.1_cli_sdk_xray/README.md](module_5.1_cli_sdk_xray/README.md) |
| **Module 5.2 (M5-T2)** | SQS (Standard, DLQ, FIFO), SNS Fan-out & Filters, DynamoDB Pipeline | [module_5.2_sqs_sns_dynamodb/README.md](module_5.2_sqs_sns_dynamodb/README.md) |
| **Module 5.3 (M5-T3)** | DynamoDB (GSI, CRUD, Locking, TTL, Streams) & Valkey Cache-Aside | [module_5.3_dynamodb_valkey/README.md](module_5.3_dynamodb_valkey/README.md) |
| **Module 5.4 (M5-T4)** | Lambda, API Gateway, Step Functions, SAM, CI/CD & Aliases | [module_5.4_lambda_apigw_sfn_sam_cicd/README.md](module_5.4_lambda_apigw_sfn_sam_cicd/README.md) |
