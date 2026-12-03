#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export ACC=$(aws sts get-caller-identity --query Account --output text)

FN=corecompute-lab-m6-slow
IID=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-m6-ec2" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text 2>/dev/null)
TOPIC=$(aws sns list-topics --query "Topics[?contains(TopicArn,'corecompute-lab-m6-ops-alerts')].TopicArn | [0]" --output text 2>/dev/null)

echo "Recovered: ACC=$ACC | IID=$IID | FN=$FN | TOPIC=$TOPIC"
