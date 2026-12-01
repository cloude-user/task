#!/bin/bash
# Usage: source recover.sh
# Reloads all Module 6.1 AWS variables if EC2 Instance Connect disconnects.

export MSYS_NO_PATHCONV=1
export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""

ACC=$(aws sts get-caller-identity --query Account --output text 2>/dev/null)
IID=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-m6-ec2" "Name=instance-state-name,Values=running,pending,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text 2>/dev/null)
TOPIC=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':corecompute-lab-ops-alerts')].TopicArn | [0]" --output text 2>/dev/null)

echo "Recovered Module 6.1 variables:"
echo "  ACC=$ACC"
echo "  IID=$IID"
echo "  TOPIC=$TOPIC"
