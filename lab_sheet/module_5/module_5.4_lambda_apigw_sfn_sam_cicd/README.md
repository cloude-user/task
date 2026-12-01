# Module 5.4 (M5-T4): Lambda, API Gateway, Step Functions, AWS SAM, CI/CD & Aliases

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** Lambda, API Gateway, and Step Functions fit within the Free Tier. CodeBuild bills per build minute (~a few cents). **Always run Lab 7 (Clean Up) the same day.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone (Includes SAM CLI)

**What this step does:** Updates your EC2 control instance, installs Python 3, `pip`, `git`, and the **AWS SAM CLI** (needed for Labs 4 & 5), clones the course repository containing all pre-built Python/JSON/YAML files, and sets `AWS_PAGER=""`.

```bash
# 1. Update OS and install Python 3, pip, zip, and Git
sudo yum update -y
sudo yum install python3 python3-pip git zip -y

# 2. Install AWS SAM CLI (required for Labs 4 & 5)
pip3 install aws-sam-cli

# 3. Clone the course repository and enter Module 5.4 directory
git clone https://github.com/cloude-user/task.git
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd

# 4. Set region, disable pager, and grab Account ID
export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
ACC=$(aws sts get-caller-identity --query Account --output text)
echo "Account=$ACC"
```

> [!TIP]
> **Runtime Note:** If `python3.14` is not yet enabled in your region, use `python3.13` (our pre-built `template.yaml` already uses `python3.13`).  
> **Session Disconnected?** Reconnect, `cd` back into `module_5.4_lambda_apigw_sfn_sam_cicd`, and run `source recover.sh`.

---

## Lab 1: Hello World Function (Cold Start vs. Warm Start)

**What this step does:** Creates an IAM execution role (`corecompute-lab-fn-role`), packages `hello/lambda_function.py`, deploys `corecompute-lab-hello`, and invokes it twice to compare the **Cold Start** (`Init Duration` shown) vs. **Warm Start** (reused container, no `Init Duration`, ~2 ms billed).

### 1. Create IAM Role & Deploy Function (`hello/` folder already has `trust.json` & `lambda_function.py`)
```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/hello

aws iam create-role --role-name corecompute-lab-fn-role --assume-role-policy-document file://trust.json --query Role.Arn --output text
aws iam attach-role-policy --role-name corecompute-lab-fn-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

sleep 10
zip -q fn.zip lambda_function.py
aws lambda create-function --function-name corecompute-lab-hello \
  --runtime python3.13 --handler lambda_function.lambda_handler \
  --role arn:aws:iam::$ACC:role/corecompute-lab-fn-role \
  --zip-file fileb://fn.zip --query "[FunctionName,Runtime,State]" --output text
```

### 2. Invoke Twice & Compare Cold vs. Warm `REPORT` Lines
```bash
aws lambda wait function-active --function-name corecompute-lab-hello
for i in 1 2; do
  aws lambda invoke --function-name corecompute-lab-hello \
    --cli-binary-format raw-in-base64-out --payload '{"name":"Asha"}' \
    --log-type Tail --query LogResult --output text out.json | base64 -d | grep -E "Hello|REPORT"
  cat out.json; echo
done
```

---

## Lab 2: Hello Over HTTPS (API Gateway HTTP API)

**What this step does:** Updates `corecompute-lab-hello` to read `?name=` from `queryStringParameters`, creates an API Gateway HTTP API (`GET /hello`), observes the initial `500` error (missing resource-based permission), adds `lambda:InvokeFunction` permission for `apigateway.amazonaws.com`, and confirms `Hello, Asha!`.

### 1. Update Function Code (`lambda_function_http.py`)
```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/hello
cp lambda_function_http.py lambda_function.py
zip -q fn.zip lambda_function.py
aws lambda update-function-code --function-name corecompute-lab-hello --zip-file fileb://fn.zip --query LastUpdateStatus --output text
aws lambda wait function-updated --function-name corecompute-lab-hello
```

### 2. Create HTTP API & Test Before Permission (Returns 500)
```bash
API=$(aws apigatewayv2 create-api --name corecompute-lab-hello-api --protocol-type HTTP \
  --target arn:aws:lambda:us-east-1:$ACC:function:corecompute-lab-hello \
  --route-key "GET /hello" --query ApiEndpoint --output text)
echo "API Endpoint: $API"

curl -s "$API/hello?name=Asha"; echo
curl -s "$API/hello"; echo
curl -s "$API/Hello"; echo
```

### 3. Add Resource-Based Permission & Re-Test (Returns 200 OK)
```bash
APIID=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-hello-api'].ApiId" --output text)
aws lambda add-permission --function-name corecompute-lab-hello \
  --statement-id apigw-invoke --action lambda:InvokeFunction \
  --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:us-east-1:$ACC:$APIID/*/*/hello" \
  --query Statement --output text

sleep 3
curl -s "$API/hello?name=Asha"; echo
curl -s "$API/hello"; echo
curl -s "$API/Hello"; echo
```

---

## Lab 3: Hello Workflow (AWS Step Functions)

**What this step does:** Builds a Standard Step Functions state machine (`corecompute-lab-hello-flow`) with a `Choice` state: if `$.name` is present it invokes Lambda, waits 3s, and succeeds; if empty (`{}`), it fails immediately without paying for a Lambda invocation.

### 1. Create Step Functions IAM Role
```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/sfn

cat > sfnpolicy.json << EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"lambda:InvokeFunction","Resource":"arn:aws:lambda:us-east-1:$ACC:function:corecompute-lab-hello"}]}
EOF

aws iam create-role --role-name corecompute-lab-sfn-role --assume-role-policy-document file://sfntrust.json --query Role.RoleName --output text
aws iam put-role-policy --role-name corecompute-lab-sfn-role --policy-name invoke-hello --policy-document file://sfnpolicy.json
```

### 2. Create State Machine & Run Both Executions
```bash
cat > flow.json << EOF
{
  "Comment": "Hello World workflow",
  "StartAt": "CheckName",
  "States": {
    "CheckName": {
      "Type": "Choice",
      "Choices": [{"Variable": "$.name", "IsPresent": true, "Next": "SayHello"}],
      "Default": "NoName"
    },
    "SayHello": {
      "Type": "Task",
      "Resource": "arn:aws:states:::lambda:invoke",
      "Parameters": {
        "FunctionName": "arn:aws:lambda:us-east-1:$ACC:function:corecompute-lab-hello",
        "Payload.\$": "\$"
      },
      "OutputPath": "\$.Payload",
      "Next": "WaitABit"
    },
    "WaitABit": {"Type": "Wait", "Seconds": 3, "Next": "Done"},
    "Done": {"Type": "Succeed"},
    "NoName": {"Type": "Fail", "Error": "NoName", "Cause": "The input had no name"}
  }
}
EOF

sleep 10
SM=$(aws stepfunctions create-state-machine --name corecompute-lab-hello-flow --definition file://flow.json --role-arn arn:aws:iam::$ACC:role/corecompute-lab-sfn-role --query stateMachineArn --output text)
echo "StateMachine: $SM"

E1=$(aws stepfunctions start-execution --state-machine-arn $SM --input '{"name":"Asha"}' --query executionArn --output text)
E2=$(aws stepfunctions start-execution --state-machine-arn $SM --input '{}' --query executionArn --output text)
sleep 7
aws stepfunctions describe-execution --execution-arn $E1 --query "[status,output]" --output text
aws stepfunctions describe-execution --execution-arn $E2 --query "[status,error,cause]" --output text
```

---

## Lab 4: Hello with AWS SAM

**What this step does:** Uses one `template.yaml` file (already in `corecompute-hello-sam/`) so AWS SAM + CloudFormation provisions the Lambda, IAM role, HTTP API, route, and invoke permission as a single stack.

### 1. Validate & Deploy Guided
```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/corecompute-hello-sam
sam validate
sam deploy --guided
```
**Answer the guided prompts as:**
- Stack Name: `corecompute-lab-hello-sam`
- AWS Region: `Enter` (`us-east-1`)
- Confirm changes before deploy: `N`
- Allow SAM CLI IAM role creation: `Y`
- Disable rollback: `N`
- HelloFunction has no authentication. Is this okay?: **`y`** *(must type `y`!)*
- Save arguments to configuration file: `Y`
- Configuration file / environment: `Enter`, `Enter`

### 2. Test Live URL, Update Greeting & Redeploy
```bash
URL=$(aws cloudformation describe-stacks --stack-name corecompute-lab-hello-sam --query "Stacks[0].Outputs[?OutputKey=='HelloUrl'].OutputValue" --output text)
echo $URL
curl -s "$URL?name=Asha"; echo; curl -s "$URL"; echo

# Update greeting and redeploy automatically using saved samconfig.toml
sed -i 's/Hello, {name}/Hi, {name}/' src/app.py
sam deploy
curl -s "$URL?name=Asha"; echo
```

---

## Lab 5: Deploy on Every Push (CI/CD with CodeCommit, CodeBuild & CodePipeline)

**What this step does:** Connects a CodeCommit Git repository to CodePipeline + CodeBuild (`buildspec.yml`). After adding deployment permissions to the CodeBuild role, every `git push` automatically runs `sam deploy`.

### 1. Create CodeCommit Repo & Push First Commit
```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/corecompute-hello-sam

git config --global credential.helper '!aws codecommit credential-helper $@'
git config --global credential.UseHttpPath true
git config --global user.name "Trainee"
git config --global user.email "trainee@example.com"

aws codecommit create-repository --repository-name corecompute-lab-hello-sam --query repositoryMetadata.cloneUrlHttp --output text
git init -b main && git add . && git commit -m "first version"
git remote add origin https://git-codecommit.us-east-1.amazonaws.com/v1/repos/corecompute-lab-hello-sam
git push -u origin main
```

### 2. Create Roles, Artifact Bucket, CodeBuild Project & Pipeline
```bash
B=corecompute-lab-pipeline-$ACC
aws s3 mb s3://$B

cat > t-build.json << 'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"codebuild.amazonaws.com"},"Action":"sts:AssumeRole"}]}
EOF
cat > t-pipeline.json << 'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"codepipeline.amazonaws.com"},"Action":"sts:AssumeRole"}]}
EOF
cat > p-build.json << 'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["logs:CreateLogGroup","logs:CreateLogStream","logs:PutLogEvents","s3:GetObject","s3:PutObject","s3:GetBucketLocation"],"Resource":"*"}]}
EOF
cat > p-pipeline.json << 'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:*","codecommit:GetBranch","codecommit:GetCommit","codecommit:UploadArchive","codecommit:GetUploadArchiveStatus","codecommit:CancelUploadArchive","codebuild:StartBuild","codebuild:BatchGetBuilds"],"Resource":"*"}]}
EOF

for R in build pipeline; do
  aws iam create-role --role-name corecompute-lab-$R-role --assume-role-policy-document file://t-$R.json --query Role.RoleName --output text
  aws iam put-role-policy --role-name corecompute-lab-$R-role --policy-name base --policy-document file://p-$R.json
done
sleep 10

aws codebuild create-project --name corecompute-lab-hello-build --source type=CODEPIPELINE --artifacts type=CODEPIPELINE \
  --environment type=LINUX_CONTAINER,image=aws/codebuild/amazonlinux-x86_64-standard:5.0,computeType=BUILD_GENERAL1_SMALL \
  --service-role arn:aws:iam::$ACC:role/corecompute-lab-build-role --query project.name --output text

cat > pipe.json << EOF
{"pipeline":{"name":"corecompute-lab-hello-pipeline","roleArn":"arn:aws:iam::$ACC:role/corecompute-lab-pipeline-role","artifactStore":{"type":"S3","location":"$B"},"stages":[
{"name":"Source","actions":[{"name":"Source","actionTypeId":{"category":"Source","owner":"AWS","provider":"CodeCommit","version":"1"},"configuration":{"RepositoryName":"corecompute-lab-hello-sam","BranchName":"main"},"outputArtifacts":[{"name":"SourceOutput"}]}]},
{"name":"Build","actions":[{"name":"Build","actionTypeId":{"category":"Build","owner":"AWS","provider":"CodeBuild","version":"1"},"configuration":{"ProjectName":"corecompute-lab-hello-build"},"inputArtifacts":[{"name":"SourceOutput"}],"outputArtifacts":[{"name":"BuildOutput"}]}]}]}}
EOF
aws codepipeline create-pipeline --cli-input-json file://pipe.json --query pipeline.name --output text
```

### 3. Fix Build Role Permissions, Retry Build, & Test `git push` Auto-Deploy
*(Wait ~60s for the initial build to fail with `AccessDenied`, then grant permissions and retry)*:
```bash
aws iam attach-role-policy --role-name corecompute-lab-build-role --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
sleep 8
PE=$(aws codepipeline list-pipeline-executions --pipeline-name corecompute-lab-hello-pipeline --query "pipelineExecutionSummaries[0].pipelineExecutionId" --output text)
aws codepipeline retry-stage-execution --pipeline-name corecompute-lab-hello-pipeline --stage-name Build --pipeline-execution-id $PE --retry-mode FAILED_ACTIONS --output text
sleep 60
aws codepipeline get-pipeline-state --name corecompute-lab-hello-pipeline --query "stageStates[].[stageName,latestExecution.status]" --output text

# Now push a code change and let the pipeline deploy automatically!
sed -i 's/Hi, {name}/Hello from the pipeline, {name}/' src/app.py
git commit -am "new greeting"
git push
sleep 75
curl -s "$URL?name=Asha"; echo
```

---

## Lab 6: Versions and a Weighted Alias (10% Canary Release)

**What this step does:** Publishes two immutable versions (`1` = `Hello`, `2` = `Namaste`), creates a `prod` alias splitting traffic 90% to v1 and 10% to v2, and invokes `prod` 20 times to verify the canary split.

```bash
cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/ver

zip -q v1.zip lambda_function.py
aws lambda create-function --function-name corecompute-lab-versions --runtime python3.13 \
  --handler lambda_function.lambda_handler --role arn:aws:iam::$ACC:role/corecompute-lab-fn-role \
  --zip-file fileb://v1.zip --query FunctionName --output text
aws lambda wait function-active --function-name corecompute-lab-versions
aws lambda publish-version --function-name corecompute-lab-versions --description "v1 hello" --query Version --output text

sed -i 's/Hello, /Namaste, /; s/"version": 1/"version": 2/' lambda_function.py
zip -q v2.zip lambda_function.py
aws lambda update-function-code --function-name corecompute-lab-versions --zip-file fileb://v2.zip --query LastUpdateStatus --output text
aws lambda wait function-updated --function-name corecompute-lab-versions
aws lambda publish-version --function-name corecompute-lab-versions --description "v2 namaste" --query Version --output text

aws lambda create-alias --function-name corecompute-lab-versions --name prod --function-version 1 \
  --routing-config '{"AdditionalVersionWeights":{"2":0.1}}' --query AliasArn --output text
aws lambda get-alias --function-name corecompute-lab-versions --name prod --query "[Name,FunctionVersion,RoutingConfig]" --output json

for i in $(seq 20); do
  aws lambda invoke --function-name corecompute-lab-versions:prod --cli-binary-format raw-in-base64-out --payload '{"name":"Asha"}' out.json > /dev/null
  cat out.json; echo
done | sort | uniq -c
```

---

## Lab 7: Clean Up Everything You Created

```bash
export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
ACC=$(aws sts get-caller-identity --query Account --output text)
APIID=$(aws apigatewayv2 get-apis --query "Items[?Name=='corecompute-lab-hello-api'].ApiId" --output text)
SM=arn:aws:states:us-east-1:$ACC:stateMachine:corecompute-lab-hello-flow

aws codepipeline delete-pipeline --name corecompute-lab-hello-pipeline
aws codebuild delete-project --name corecompute-lab-hello-build
aws codecommit delete-repository --repository-name corecompute-lab-hello-sam
aws s3 rb s3://corecompute-lab-pipeline-$ACC --force

cd ~/task/assignments/module_5/module_5.4_lambda_apigw_sfn_sam_cicd/corecompute-hello-sam
sam delete --no-prompts --stack-name corecompute-lab-hello-sam --region us-east-1

aws stepfunctions delete-state-machine --state-machine-arn $SM
aws apigatewayv2 delete-api --api-id $APIID
aws lambda delete-function --function-name corecompute-lab-hello
aws lambda delete-function --function-name corecompute-lab-versions

for G in /aws/lambda/corecompute-lab-hello /aws/lambda/corecompute-lab-versions /aws/codebuild/corecompute-lab-hello-build; do
  aws logs delete-log-group --log-group-name $G
done

aws iam detach-role-policy --role-name corecompute-lab-build-role --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam delete-role-policy --role-name corecompute-lab-build-role --policy-name base
aws iam delete-role-policy --role-name corecompute-lab-pipeline-role --policy-name base
aws iam delete-role-policy --role-name corecompute-lab-sfn-role --policy-name invoke-hello
for R in build pipeline sfn; do aws iam delete-role --role-name corecompute-lab-$R-role; done

aws iam detach-role-policy --role-name corecompute-lab-fn-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name corecompute-lab-fn-role
```

**Verify nothing remains:**
```bash
aws lambda list-functions --query "Functions[?contains(FunctionName,'corecompute-lab')].FunctionName" --output text
aws iam list-roles --query "Roles[?contains(RoleName,'corecompute-lab-')].RoleName" --output text
aws cloudformation list-stacks --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE --query "StackSummaries[].StackName" --output text
aws s3api list-buckets --query "Buckets[?contains(Name,'corecompute-lab-pipeline')].Name" --output text
aws codecommit list-repositories --output text
```
