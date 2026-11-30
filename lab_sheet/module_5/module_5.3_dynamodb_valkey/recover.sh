#!/bin/bash
# Usage: source recover.sh
# Reloads all Module 5.3 AWS resource IDs/endpoints if EC2 Instance Connect disconnects.

export MSYS_NO_PATHCONV=1
export AWS_DEFAULT_REGION=us-east-1

VPC=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query "Vpcs[0].VpcId" --output text 2>/dev/null)
CSG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=corecompute-lab-client-sg" --query "SecurityGroups[0].GroupId" --output text 2>/dev/null)
KSG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC" "Name=group-name,Values=corecompute-lab-cache-sg" --query "SecurityGroups[0].GroupId" --output text 2>/dev/null)
SUBS=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC" "Name=availability-zone,Values=us-east-1a,us-east-1b,us-east-1c" --query "Subnets[].SubnetId" --output text 2>/dev/null | tr '\t' ' ')

IID=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-cache-client" "Name=instance-state-name,Values=running,pending,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text 2>/dev/null)
EP=$(aws elasticache describe-serverless-caches --serverless-cache-name corecompute-lab-cache --query "ServerlessCaches[0].Endpoint.Address" --output text 2>/dev/null)

echo "Recovered Module 5.3 variables:"
echo "  VPC=$VPC | CSG=$CSG | KSG=$KSG"
echo "  IID=$IID | EP=$EP"
