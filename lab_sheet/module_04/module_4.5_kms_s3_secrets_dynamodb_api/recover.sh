#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export AC=$(aws sts get-caller-identity --query Account --output text)

KID=$(aws kms describe-key --key-id alias/corecompute-lab-key --query "KeyMetadata.KeyId" --output text 2>/dev/null)
KARN=$(aws kms describe-key --key-id alias/corecompute-lab-key --query "KeyMetadata.Arn" --output text 2>/dev/null)
B=$(aws s3api list-buckets --query "Buckets[?starts_with(Name,'corecompute-lab-sec-')].Name | [0]" --output text 2>/dev/null)
SARN=$(aws secretsmanager describe-secret --secret-id corecompute-lab-secret --query ARN --output text 2>/dev/null)
TARN=$(aws dynamodb describe-table --table-name corecompute-lab-items --query Table.TableArn --output text 2>/dev/null)
RARN=$(aws iam get-role --role-name corecompute-lab-fn-role --query Role.Arn --output text 2>/dev/null)
API=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-api'].ApiId | [0]" --output text 2>/dev/null)
U=""
if [ -n "$API" ] && [ "$API" != "None" ]; then
  U="https://$API.execute-api.us-east-1.amazonaws.com"
fi

echo "Recovered: AC=$AC | KID=$KID | B=$B | API=$API | U=$U"
