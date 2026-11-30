#!/bin/bash
# Usage: source recover.sh
# Reloads all Module 5.1 AWS variables if EC2 Instance Connect disconnects.

export MSYS_NO_PATHCONV=1
export AWS_DEFAULT_REGION=us-east-1

AC=$(aws sts get-caller-identity --query Account --output text 2>/dev/null)
BUCKET=$(aws s3api list-buckets --query "Buckets[?starts_with(Name, 'corecompute-lab-m5-$AC-')].Name | [0]" --output text 2>/dev/null)
RA=$(aws iam get-role --role-name corecompute-lab-xray-role --query Role.Arn --output text 2>/dev/null)

echo "Recovered Module 5.1 variables:"
echo "  AC=$AC | BUCKET=$BUCKET | RA=$RA"
