#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1

G=$(aws bedrock list-guardrails --query "guardrails[?name=='corecompute-lab-m7-guardrail'].id | [0]" --output text 2>/dev/null)
D=$(aws sagemaker list-domains --query "Domains[0].DomainId" --output text 2>/dev/null)

echo "Recovered: G=$G | Domain=$D"
