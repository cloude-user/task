# Module 4.5 (M4-T5): KMS, S3 SSE-KMS & TLS-Only, Secrets Manager, DynamoDB & HTTP API

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** A customer-managed KMS key costs ~\$1/month (prorated) and a secret ~\$0.40/month. **Always run Lab 7 (Clean Up) the same day.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_4/module_4.5_kms_s3_secrets_dynamodb_api

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export AC=$(aws sts get-caller-identity --query Account --output text)
echo "Account=$AC"
```

> [!TIP]
> **Session Disconnected?** Reconnect to `ec2-cli`, `cd` back into `module_4.5_kms_s3_secrets_dynamodb_api`, and run `source recover.sh` to reload `$AC`, `$KID`, `$KARN`, `$B`, `$SARN`, `$TARN`, `$RARN`, `$API`, and `$U`!

---

## Lab 1: A Customer Managed KMS Key

```bash
KID=$(aws kms create-key --description corecompute-lab-key --query KeyMetadata.KeyId --output text)
aws kms create-alias --alias-name alias/corecompute-lab-key --target-key-id $KID
aws kms enable-key-rotation --key-id $KID
KARN=$(aws kms describe-key --key-id $KID --query KeyMetadata.Arn --output text)

aws kms get-key-rotation-status --key-id $KID --query KeyRotationEnabled --output text
aws kms list-aliases --query "Aliases[?AliasName=='alias/corecompute-lab-key'].AliasName" --output text
echo "KID=$KID"
```

---

## Lab 2: S3 with SSE-KMS, a Bucket Key & a TLS-Only Rule

```bash
B=corecompute-lab-sec-$AC-$RANDOM
aws s3api create-bucket --bucket $B
aws s3api put-public-access-block --bucket $B \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket $B \
  --server-side-encryption-configuration "{\"Rules\":[{\"ApplyServerSideEncryptionByDefault\":{\"SSEAlgorithm\":\"aws:kms\",\"KMSMasterKeyID\":\"$KARN\"},\"BucketKeyEnabled\":true}]}"

cat > tls.json <<EOF
{"Version":"2012-10-17","Statement":[{"Sid":"TlsOnly","Effect":"Deny","Principal":"*","Action":"s3:*","Resource":["arn:aws:s3:::$B","arn:aws:s3:::$B/*"],"Condition":{"Bool":{"aws:SecureTransport":"false"}}}]}
EOF
aws s3api put-bucket-policy --bucket $B --policy file://tls.json

echo hello > h.txt
aws s3api put-object --bucket $B --key h.txt --body h.txt --query "[ServerSideEncryption,BucketKeyEnabled]" --output text
aws s3api head-object --bucket $B --key h.txt --query "[ServerSideEncryption,SSEKMSKeyId]" --output text
aws s3api get-object --bucket $B --key h.txt /tmp/o.txt --endpoint-url http://s3.us-east-1.amazonaws.com
aws s3api get-object --bucket $B --key h.txt /tmp/o.txt --query ServerSideEncryption --output text
```
*(Expected: `put-object` prints `aws:kms True`; plain HTTP `get-object` fails with `AccessDenied`; HTTPS `get-object` succeeds and prints `aws:kms`.)*

---

## Lab 3: A Secret in Secrets Manager

```bash
SARN=$(aws secretsmanager create-secret --name corecompute-lab-secret \
  --secret-string lab-demo-value-123 --kms-key-id $KARN --query ARN --output text)
aws secretsmanager get-secret-value --secret-id corecompute-lab-secret --query SecretString --output text
```

---

## Lab 4: DynamoDB, a Narrow Role & a Lambda Function

```bash
aws dynamodb create-table --table-name corecompute-lab-items \
  --attribute-definitions AttributeName=id,AttributeType=S \
  --key-schema AttributeName=id,KeyType=HASH --billing-mode PAY_PER_REQUEST
aws dynamodb wait table-exists --table-name corecompute-lab-items
TARN=$(aws dynamodb describe-table --table-name corecompute-lab-items --query Table.TableArn --output text)

cat > access.json <<EOF
{"Version":"2012-10-17","Statement":[
  {"Effect":"Allow","Action":["dynamodb:PutItem","dynamodb:GetItem"],"Resource":"$TARN"},
  {"Effect":"Allow","Action":"secretsmanager:GetSecretValue","Resource":"$SARN"},
  {"Effect":"Allow","Action":"kms:Decrypt","Resource":"$KARN"}
]}
EOF

RARN=$(aws iam create-role --role-name corecompute-lab-fn-role --assume-role-policy-document file://trust.json --query Role.Arn --output text)
aws iam attach-role-policy --role-name corecompute-lab-fn-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam put-role-policy --role-name corecompute-lab-fn-role --policy-name corecompute-lab-fn-access --policy-document file://access.json
sleep 12

python3 -c "import zipfile; z=zipfile.ZipFile('fn.zip','w'); z.write('index.py'); z.close()"
aws lambda create-function --function-name corecompute-lab-fn \
  --runtime python3.13 --handler index.handler --timeout 10 \
  --role $RARN --zip-file fileb://fn.zip \
  --environment "Variables={TABLE=corecompute-lab-items,SECRET=$SARN}"
```

---

## Lab 5: An HTTP API in Front of the Function

```bash
API=$(aws apigatewayv2 create-api --name corecompute-lab-api --protocol-type HTTP --query ApiId --output text)
FARN=$(aws lambda get-function --function-name corecompute-lab-fn --query Configuration.FunctionArn --output text)
INT=$(aws apigatewayv2 create-integration --api-id $API --integration-type AWS_PROXY \
  --integration-uri $FARN --payload-format-version 2.0 --query IntegrationId --output text)
for r in "POST /items" "GET /items/{id}" "GET /secret-check"; do
  aws apigatewayv2 create-route --api-id $API --route-key "$r" --target integrations/$INT > /dev/null
done
aws apigatewayv2 create-stage --api-id $API --stage-name '$default' --auto-deploy > /dev/null
aws lambda add-permission --function-name corecompute-lab-fn --statement-id apigw \
  --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:us-east-1:$AC:$API/*/*" > /dev/null

U=https://$API.execute-api.us-east-1.amazonaws.com
echo "API URL: $U"

curl -s -X POST $U/items -H "content-type: application/json" -d '{"id":"p1","name":"widget"}' -w " [%{http_code}]\n"
curl -s $U/items/p1 -w " [%{http_code}]\n"
curl -s $U/items/zzz -w " [%{http_code}]\n"
curl -s $U/secret-check -w " [%{http_code}]\n"
curl -s $U/nothing -w " [%{http_code}]\n"
aws dynamodb get-item --table-name corecompute-lab-items --key '{"id":{"S":"p1"}}' --query Item.name.S --output text
```

---

## Lab 6: Challenge *(Optional)*
- Create `corecompute-lab-q` and `corecompute-lab-dlq` (redrive policy `maxReceiveCount=3`), trigger a failing Lambda from `corecompute-lab-q`, and alarm on `ApproximateNumberOfMessagesVisible > 0` on `corecompute-lab-dlq`.

---

## Lab 7: Clean Up

```bash
source recover.sh

aws apigatewayv2 delete-api --api-id $API
aws lambda delete-function --function-name corecompute-lab-fn
aws logs delete-log-group --log-group-name /aws/lambda/corecompute-lab-fn
aws iam delete-role-policy --role-name corecompute-lab-fn-role --policy-name corecompute-lab-fn-access
aws iam detach-role-policy --role-name corecompute-lab-fn-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name corecompute-lab-fn-role
aws dynamodb delete-table --table-name corecompute-lab-items

aws s3 rm s3://$B --recursive
aws s3api delete-bucket --bucket $B
aws secretsmanager delete-secret --secret-id corecompute-lab-secret --recovery-window-in-days 7
aws kms delete-alias --alias-name alias/corecompute-lab-key
aws kms schedule-key-deletion --key-id $KID --pending-window-in-days 7
```
