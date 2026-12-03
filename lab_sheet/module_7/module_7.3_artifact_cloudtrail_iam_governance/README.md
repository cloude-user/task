# Module 7.3 (M7-T3): AWS Artifact, CloudTrail, Least-Privilege IAM & AI Governance

**Region:** `us-east-1` (N. Virginia) *(Artifact and IAM are global services)*  
**Cost Warning:** Everything here is read-only or free. **Do NOT enable GuardDuty, Inspector, or Macie, and do NOT create KMS keys.** Never attach the test IAM policy to any user or role.

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_7/module_7.3_artifact_cloudtrail_iam_governance

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
```

---

## Lab 1: Find Compliance Evidence in AWS Artifact *(Console)*

1. Open **AWS Artifact → Reports**.
2. Filter by `PCI`, then `Clear filters`, then try `SOC` and `ISO`, and check **Third-party reports** (`0` reports is normal).

| Question | Answer |
| :--- | :--- |
| Which standard proves card payment security? | **PCI DSS** |
| Which standard would a European customer ask about for personal data? | **GDPR** |
| How many third-party reports does your account show? | `0` |
| Does Artifact prove your own application is compliant? Why? | **No** — Artifact only proves AWS's side under the Shared Responsibility Model; you must secure what you build in the cloud. |

---

## Lab 2: Follow an Audit Trail in CloudTrail *(Console + CLI)*

* **Console:** **CloudTrail → Event history → Lookup attribute: `Event name` → `DeleteGuardrail`** (or `ConsoleLogin` / `CreateGuardrail`), click an event to inspect `Event time`, `User name`, `Event name`, `Event source`, `Read-only = false`, `AWS region`. *(Blur access key and source IP if sharing.)*
* **CLI (`ec2-cli`):**
  ```bash
  aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=DeleteGuardrail \
    --max-results 3 --query 'Events[].[EventTime,Username,EventName,EventSource]' --output text
  ```
  *(If empty, swap `DeleteGuardrail` for `CreateGuardrail` or `ConsoleLogin`.)*

---

## Lab 3: Write & Test a Least-Privilege Policy (`policy.json` is in this folder)

### 1. Create the Policy (Console or CLI — do NOT attach it to any user/role)
```bash
aws iam create-policy --policy-name udaan-lab-bedrock-novalite-only \
  --policy-document file://policy.json \
  --description "Lab 3 policy to invoke one Bedrock model only" \
  --query "Policy.[PolicyName,Arn]" --output text
```
*(Note: If creating in the Console, avoid `:` in the Description field — use plain text like `Lab 3 policy to invoke one Bedrock model only`.)*

### 2. Simulate 3 Requests with `iam simulate-custom-policy`
```bash
for t in \
  "bedrock:InvokeModel amazon.nova-lite-v1:0" \
  "bedrock:InvokeModel amazon.nova-pro-v1:0" \
  "bedrock:DeleteGuardrail amazon.nova-lite-v1:0"; do
  set -- $t
  R=$(aws iam simulate-custom-policy --policy-input-list "$(cat policy.json)" \
    --action-names $1 --resource-arns arn:aws:bedrock:us-east-1::foundation-model/$2 \
    --query 'EvaluationResults[0].EvalDecision' --output text)
  echo "$1 on $2 = $R"
done
```
**Expected:**
- `bedrock:InvokeModel on amazon.nova-lite-v1:0 = allowed`
- `bedrock:InvokeModel on amazon.nova-pro-v1:0 = implicitDeny`
- `bedrock:DeleteGuardrail on amazon.nova-lite-v1:0 = implicitDeny`

---

## Lab 4: Review Posture, Scope & Shared Responsibility *(Read-Only)*

1. **IAM → Dashboard:** Read **Security recommendations** (root MFA, no active root access keys).
2. **Amazon Bedrock → Test → Watermark detection:** Inspect the tool (do not upload anything or enable paid security services).

### Reference Tables
- **Shared Responsibility:**
  - Physical security of data centres → **AWS**
  - Encrypting training data in S3 → **Customer**
  - IAM permissions on the Bedrock role → **Customer**
  - Patching the Bedrock service infrastructure → **AWS**
  - Validating model output before showing it to customers → **Customer**

---

## Lab 5: Clean Up

```bash
A=$(aws sts get-caller-identity --query Account --output text)
aws iam delete-policy --policy-arn arn:aws:iam::$A:policy/udaan-lab-bedrock-novalite-only
echo "policies left: [$(aws iam list-policies --scope Local --query "Policies[?starts_with(PolicyName,'udaan')].PolicyName" --output text)]"
```
*(Confirm GuardDuty, Inspector, and Macie were **not** enabled.)*
