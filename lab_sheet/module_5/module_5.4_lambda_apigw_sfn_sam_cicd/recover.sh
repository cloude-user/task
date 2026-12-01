#!/bin/bash
# Usage: source recover.sh
# Reloads all Module 5.4 AWS variables if EC2 Instance Connect disconnects.

export MSYS_NO_PATHCONV=1
export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""

ACC=$(aws sts get-caller-identity --query Account --output text 2>/dev/null)
API=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-hello-api'].ApiEndpoint | [0]" --output text 2>/dev/null)
APIID=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-hello-api'].ApiId | [0]" --output text 2>/dev/null)
SM="arn:aws:states:us-east-1:${ACC}:stateMachine:corecompute-lab-hello-flow"
B="corecompute-lab-pipeline-${ACC}"
URL=$(aws cloudformation describe-stacks --stack-name corecompute-lab-hello-sam --query "Stacks[0].Outputs[?OutputKey=='HelloUrl'].OutputValue" --output text 2>/dev/null)

echo "Recovered Module 5.4 variables:"
echo "  ACC=$ACC | APIID=$APIID"
echo "  API=$API"
echo "  URL=$URL"
echo "  SM=$SM"
