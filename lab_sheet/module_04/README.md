# Module 4: AWS Solutions Architect (Load Balancing, Auto Scaling & Caching)

**Trainer:** Sundeep Hiremat  
**Center:** TASK Nalgonda  
**Course:** Cloud Software Developer

---

## 🛠️ Step 0: One-Time EC2 Control Instance Setup (Run Once)

Launch a free-tier **`t2.micro` / `t3.micro` Amazon Linux 2023** EC2 instance with an **IAM Role** (`AdministratorAccess` or VPC/EC2/ELB/ASG/ElastiCache/SSM/IAM permissions), connect via **EC2 Instance Connect**, and run:

```bash
# 1. Update packages and install Python 3, pip, and Git
sudo yum update -y
sudo yum install python3 python3-pip git -y

# 2. Clone the course repository containing all lab scripts and helper files
git clone https://github.com/cloude-user/task.git

# 3. Verify AWS CLI & region
export AWS_DEFAULT_REGION=us-east-1
aws sts get-caller-identity
```

> [!TIP]
> **Using Windows Git Bash instead of EC2?**  
> Run `export MSYS_NO_PATHCONV=1` at the start of your Git Bash session so Git Bash does not rewrite paths like `/api/*` or `/aws/service/...` into Windows paths.

---

## 📚 Module 4 Lab Index

| Lab | Topic | Directory & Guide |
| :--- | :--- | :--- |
| **Module 4.3 (M4-T3)** | ALB, Path Routing, Health Checks, Sticky Sessions & NLB | [module_4.3_alb_nlb_health_checks/README.md](module_4.3_alb_nlb_health_checks/README.md) |
| **Module 4.4 (M4-T4)** | Auto Scaling Group, Target Tracking & Multi-AZ Valkey Cache | [module_4.4_asg_valkey/README.md](module_4.4_asg_valkey/README.md) |
