#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export ACC=$(aws sts get-caller-identity --query Account --output text)

KID=$(aws kms describe-key --key-id alias/corecompute-lab-app-key --query "KeyMetadata.KeyId" --output text 2>/dev/null)
POOL=$(aws cognito-idp list-user-pools --max-results 20 --query "UserPools[?Name=='corecompute-lab-users'].Id | [0]" --output text 2>/dev/null)
CLIENT=""
if [ -n "$POOL" ] && [ "$POOL" != "None" ]; then
  CLIENT=$(aws cognito-idp list-user-pool-clients --user-pool-id $POOL --query "UserPoolClients[?ClientName=='corecompute-lab-spa'].ClientId | [0]" --output text 2>/dev/null)
fi
EMAIL=lab.user@example.com
FN=corecompute-lab-m6-hello-auth
API=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-secure-api'].ApiId | [0]" --output text 2>/dev/null)
U=""
if [ -n "$API" ] && [ "$API" != "None" ]; then
  U="https://$API.execute-api.us-east-1.amazonaws.com"
fi
LG=corecompute-lab-api-access
LGARN=$(aws logs describe-log-groups --log-group-name-prefix $LG --query "logGroups[0].arn" --output text 2>/dev/null | sed 's/:\*$//')

echo "Recovered: ACC=$ACC | KID=$KID | POOL=$POOL | CLIENT=$CLIENT | API=$API | U=$U"
