#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1

VPC=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query "Vpcs[0].VpcId" --output text)
S1=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1a --query "Subnets[0].SubnetId" --output text)
S2=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1b --query "Subnets[0].SubnetId" --output text)

ALBSG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=corecompute-lab-alb-sg" --query "SecurityGroups[0].GroupId" --output text 2>/dev/null)
WEBSG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=corecompute-lab-web-sg" --query "SecurityGroups[0].GroupId" --output text 2>/dev/null)
TG=$(aws elbv2 describe-target-groups --names corecompute-lab-tg --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null)
ALB=$(aws elbv2 describe-load-balancers --names corecompute-lab-alb --query "LoadBalancers[0].LoadBalancerArn" --output text 2>/dev/null)
DNS=$(aws elbv2 describe-load-balancers --names corecompute-lab-alb --query "LoadBalancers[0].DNSName" --output text 2>/dev/null)

echo "Recovered: VPC=$VPC | S1=$S1 | S2=$S2 | ALBSG=$ALBSG | WEBSG=$WEBSG | DNS=$DNS"
