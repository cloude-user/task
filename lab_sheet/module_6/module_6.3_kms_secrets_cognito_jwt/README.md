# Module 6.3 (M6-T3): KMS, Secrets Manager, Cognito User Pool & HTTP API JWT Authorizer

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** A KMS Customer Managed Key costs \$1/month (prorated). **Always run Lab 6 (Clean Up) before logging out.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_6/module_6.3_kms_secrets_cognito_jwt

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export ACC=$(aws sts get-caller-identity --query Account --output text)
echo "Account=$ACC"
```

> [!TIP]
> **Session Disconnected?** Reconnect to `ec2-cli`, `cd` back into `module_6.3_kms_secrets_cognito_jwt`, and run `source recover.sh` to reload `$ACC`, `$KID`, `$POOL`, `$CLIENT`, `$API`, `$U`, and `$LGARN`!

---

## Lab 1: A Customer Managed Key (AWS KMS)

```bash
KID=$(aws kms create-key --description corecompute-lab-app-key --query KeyMetadata.KeyId --output text)
aws kms create-alias --alias-name alias/corecompute-lab-app-key --target-key-id $KID
aws kms enable-key-rotation --key-id $KID --rotation-period-in-days 365
echo "KID=$KID"

echo -n "hello" > hello.txt
aws kms encrypt --key-id alias/corecompute-lab-app-key --plaintext fileb://hello.txt \
  --query CiphertextBlob --output text | base64 -d > hello.enc
aws kms decrypt --ciphertext-blob fileb://hello.enc \
  --query Plaintext --output text | base64 -d; echo

aws kms get-key-rotation-status --key-id $KID --query "[KeyRotationEnabled,RotationPeriodInDays]" --output text
```

---

## Lab 2: A Dummy Secret (AWS Secrets Manager)

```bash
aws secretsmanager create-secret --name corecompute-lab/hello-secret \
  --secret-string "hello-secret-123" --kms-key-id alias/corecompute-lab-app-key \
  --query Name --output text
aws secretsmanager get-secret-value --secret-id corecompute-lab/hello-secret \
  --query SecretString --output text
```

---

## Lab 3: A Cognito User Pool with One User

```bash
POOL=$(aws cognito-idp create-user-pool --pool-name corecompute-lab-users --username-attributes email \
  --policies 'PasswordPolicy={MinimumLength=8,RequireUppercase=true,RequireLowercase=true,RequireNumbers=true,RequireSymbols=true}' \
  --query UserPool.Id --output text)
CLIENT=$(aws cognito-idp create-user-pool-client --user-pool-id $POOL --client-name corecompute-lab-spa \
  --no-generate-secret --explicit-auth-flows ALLOW_USER_PASSWORD_AUTH ALLOW_REFRESH_TOKEN_AUTH \
  --query UserPoolClient.ClientId --output text)

EMAIL=lab.user@example.com
aws cognito-idp admin-create-user --user-pool-id $POOL --username $EMAIL \
  --user-attributes Name=email,Value=$EMAIL Name=email_verified,Value=true \
  --message-action SUPPRESS --query User.UserStatus --output text
aws cognito-idp admin-set-user-password --user-pool-id $POOL --username $EMAIL \
  --password 'Hello-Lab-2026!' --permanent
aws cognito-idp admin-get-user --user-pool-id $POOL --username $EMAIL --query UserStatus --output text
echo "POOL=$POOL | CLIENT=$CLIENT"
```

---

## Lab 4: An API That Greets Only Signed-In Users

### 1. Deploy Lambda Function (`hello.py` & `trust.json` are in this folder)
```bash
zip -q hello.zip hello.py
aws iam create-role --role-name corecompute-lab-m6-hello-auth-role --assume-role-policy-document file://trust.json --query Role.RoleName --output text
aws iam attach-role-policy --role-name corecompute-lab-m6-hello-auth-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
sleep 12

FN=corecompute-lab-m6-hello-auth
aws lambda create-function --function-name $FN --runtime python3.13 --handler hello.lambda_handler \
  --role arn:aws:iam::$ACC:role/corecompute-lab-m6-hello-auth-role --zip-file fileb://hello.zip \
  --query FunctionName --output text
```

### 2. Create HTTP API, JWT Authorizer & Protected `GET /hello` Route
```bash
API=$(aws apigatewayv2 create-api --name corecompute-lab-secure-api --protocol-type HTTP --query ApiId --output text)
FNARN=$(aws lambda get-function --function-name $FN --query Configuration.FunctionArn --output text)
INT=$(aws apigatewayv2 create-integration --api-id $API --integration-type AWS_PROXY \
  --integration-uri $FNARN --payload-format-version 2.0 --query IntegrationId --output text)
AUTH=$(aws apigatewayv2 create-authorizer --api-id $API --authorizer-type JWT --name corecompute-lab-cognito-auth \
  --identity-source '$request.header.Authorization' \
  --jwt-configuration "Audience=$CLIENT,Issuer=https://cognito-idp.us-east-1.amazonaws.com/$POOL" \
  --query AuthorizerId --output text)
aws apigatewayv2 create-route --api-id $API --route-key 'GET /hello' --target integrations/$INT \
  --authorization-type JWT --authorizer-id $AUTH --query RouteKey --output text
aws apigatewayv2 create-stage --api-id $API --stage-name '$default' --auto-deploy --query StageName --output text
aws lambda add-permission --function-name $FN --statement-id apigw --action lambda:InvokeFunction \
  --principal apigateway.amazonaws.com --source-arn "arn:aws:execute-api:us-east-1:$ACC:$API/*/*/hello" > /dev/null

U=https://$API.execute-api.us-east-1.amazonaws.com
echo "API URL: $U"
```

### 3. Test Without Token (`401`) & With Cognito Access Token (`200`)
```bash
TOKEN=$(aws cognito-idp initiate-auth --client-id $CLIENT --auth-flow USER_PASSWORD_AUTH \
  --auth-parameters USERNAME=$EMAIL,PASSWORD='Hello-Lab-2026!' \
  --query AuthenticationResult.AccessToken --output text)

curl -s $U/hello -w " [%{http_code}]\n"
curl -s -H "Authorization: Bearer $TOKEN" $U/hello -w " [%{http_code}]\n"
```

---

## Lab 5: Challenge — Access Logs

```bash
LG=corecompute-lab-api-access
aws logs create-log-group --log-group-name $LG
LGARN=$(aws logs describe-log-groups --log-group-name-prefix $LG --query 'logGroups[0].arn' --output text | sed 's/:\*$//')

aws apigatewayv2 update-stage --api-id $API --stage-name '$default' \
  --access-log-settings "{\"DestinationArn\":\"$LGARN\",\"Format\":\"\$context.requestId \$context.status \$context.routeKey\"}" \
  --query AccessLogSettings.Format --output text

curl -s -o /dev/null $U/hello
curl -s -o /dev/null -H "Authorization: Bearer $TOKEN" $U/hello
sleep 30
aws logs filter-log-events --log-group-name $LG --query 'events[].message' --output text | tr '\t' '\n'
```

---

## Lab 6: Clean Up

```bash
source recover.sh

aws apigatewayv2 delete-api --api-id $API
aws lambda delete-function --function-name $FN
aws logs delete-log-group --log-group-name /aws/lambda/$FN
aws logs delete-log-group --log-group-name $LG
aws iam detach-role-policy --role-name corecompute-lab-m6-hello-auth-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name corecompute-lab-m6-hello-auth-role
aws cognito-idp delete-user-pool --user-pool-id $POOL
aws secretsmanager delete-secret --secret-id corecompute-lab/hello-secret --force-delete-without-recovery
aws kms delete-alias --alias-name alias/corecompute-lab-app-key
aws kms schedule-key-deletion --key-id $KID --pending-window-in-days 7

# Verify nothing remains
aws apigatewayv2 get-apis --query "Items[?contains(Name,'corecompute-lab')].Name" --output text
aws cognito-idp list-user-pools --max-results 20 --query "UserPools[?contains(Name,'corecompute-lab')].Name" --output text
aws lambda list-functions --query "Functions[?contains(FunctionName,'corecompute-lab')].FunctionName" --output text
aws iam list-roles --query "Roles[?contains(RoleName,'corecompute-lab-m6-hello')].RoleName" --output text
aws kms describe-key --key-id $KID --query "KeyMetadata.[KeyState,DeletionDate]" --output text
```
