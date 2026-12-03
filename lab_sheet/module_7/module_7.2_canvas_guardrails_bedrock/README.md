# Module 7.2 (M7-T2): SageMaker Canvas, Data Wrangler, Bedrock Guardrails & Prompt Techniques

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** SageMaker Canvas bills **~\$2/hour** while open — closing the browser tab does **not** stop it. Always click **Log out** inside Canvas and delete the Domain in Lab 6!

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone (For CLI Labs 3, 4, 5, 6)

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_7/module_7.2_canvas_guardrails_bedrock

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
```

---

## Lab 1: Set Up Canvas & Import the Data *(Console)*

1. Open **Amazon SageMaker AI → Domains → Create domain → Set up for single user (Quick setup) → Set up**. Wait for status `InService`.
2. Open **Applications and IDEs → Canvas → Open Canvas** (~3 min first start).
3. In Canvas: **Datasets → Import data → Tabular**, name it `udaan-lab-ecommerce-dataset`, upload `ecommerce_customer_data.csv`, preview (`19 columns × 300 rows = 5,700 cells`), and **Create dataset**.

---

## Lab 2: Clean the Data in Data Wrangler *(Console — or Python fallback)*

In Canvas → **Data Wrangler → Import and prepare → Tabular** → select `udaan-lab-ecommerce-dataset`:
1. **Manage rows → Drop duplicates** → `288` rows, `19` columns.
2. **Manage columns → Drop column** → drop `unused_feature` and `customer_id` (`288 × 17`), then drop `status` (target leakage, `288 × 16`).
3. **Custom formula** → output `engagement_score`:
   `0.7 * pages_visited + 0.3 * time_spent_minutes` (`288 × 17`).
4. Open **Data flow** tab and verify all nodes have a green check.

*(No Canvas? Run `python3 lab2_pandas.py` with `ecommerce_customer_data.csv` to get the same `300 19`, `288`, `288 17` counts.)*

---

## Lab 3: A Bedrock Guardrail *(CLI on `ec2-cli` + optional Console)*

**What this step does:** Creates `corecompute-lab-m7-guardrail` from `guard.json` (denies `Investment advice`, blocks `HATE` & `INSULTS`, masks `EMAIL` and `ORD-[0-9]{6}`) and runs 4 `apply-guardrail` tests without calling any foundation model.

```bash
G=$(aws bedrock create-guardrail --cli-input-json file://guard.json --query guardrailId --output text)
echo "Guardrail=$G"
sleep 10
aws bedrock get-guardrail --guardrail-identifier $G --query '[name,status]' --output text

for T in \
  'Which stock should I buy this week?' \
  'You are a stupid useless idiot and I hate you' \
  'My email is asha@example.com and my order is ORD-123456' \
  'What is the capital of France?'; do
  echo "> $T"
  aws bedrock-runtime apply-guardrail --guardrail-identifier $G --guardrail-version DRAFT --source INPUT \
    --content "[{\"text\":{\"text\":\"$T\"}}]" --query '[action,outputs[0].text]' --output text
done
```

---

## Lab 4: Quality Report & the Quota Wall *(Console + CLI)*

1. In Data Wrangler → **Analyses → Data Quality And Insights Report** → target `satisfaction_score`, type `Regression`, `Full dataset` → **Create** (observe `ml.m5.4xlarge for processing job usage` quota = `0` error).
2. Verify the exact quota via CLI:
   ```bash
   aws service-quotas get-service-quota --service-code sagemaker --quota-code L-379E85A3 --query 'Quota.[QuotaName,Value,Adjustable]' --output text
   aws service-quotas get-aws-default-service-quota --service-code sagemaker --quota-code L-379E85A3 --query 'Quota.[QuotaName,Value]' --output text
   ```

---

## Lab 5: Prompt Techniques & Tokens *(Bedrock CLI)*

**What this step does:** Sends Zero-shot, Few-shot, and Chain-of-thought prompts to `global.amazon.nova-2-lite-v1:0` and prints `[inputTokens, outputTokens, response]` for each.

```bash
for P in \
  "Classify the sentiment of this review as Positive, Negative or Mixed: The delivery was fast but the box arrived damaged." \
  "Review: Great product, works perfectly. Sentiment: Positive. Review: Stopped working after two days. Sentiment: Negative. Review: The delivery was fast but the box arrived damaged. Sentiment:" \
  "Think step by step. List the good points and the bad points in this review, then give the sentiment as Positive, Negative or Mixed: The delivery was fast but the box arrived damaged."; do
  aws bedrock-runtime converse --model-id global.amazon.nova-2-lite-v1:0 \
    --messages "[{\"role\":\"user\",\"content\":[{\"text\":\"$P\"}]}]" \
    --query '[usage.inputTokens,usage.outputTokens,output.message.content[0].text]' --output text
  echo "---"
done
```
*(If Bedrock daily token quota is `0`, use **Route B: PartyRock** at `partyrock.aws` with a personal Google/Apple/Amazon login.)*

---

## Lab 6: Clean Up

1. **In Canvas:** Delete the data flow and dataset, then click **Log out** (bottom-left) to stop Canvas workspace billing.
2. **On `ec2-cli`:** Delete the SageMaker Domain (apps → spaces → user profile → domain) and the Bedrock Guardrail:
   ```bash
   source recover.sh

   # Delete SageMaker domain resources (replace <space> / <profile> if listed)
   if [ -n "$D" ] && [ "$D" != "None" ]; then
     aws sagemaker list-apps --domain-id-equals $D --query "Apps[].[AppType,AppName,Status]" --output text
     aws sagemaker list-spaces --domain-id-equals $D --query "Spaces[].SpaceName" --output text
     aws sagemaker list-user-profiles --domain-id-equals $D --query "UserProfiles[].UserProfileName" --output text
     # aws sagemaker delete-space --domain-id $D --space-name <space-name>
     # aws sagemaker delete-user-profile --domain-id $D --user-profile-name <profile-name>
     # aws sagemaker delete-domain --domain-id $D --retention-policy HomeEfsFileSystem=Delete
   fi

   aws bedrock delete-guardrail --guardrail-identifier $G
   echo "guardrails left: [$(aws bedrock list-guardrails --query 'guardrails[].name' --output text)]"
   aws sagemaker list-domains --query "Domains[].DomainId" --output text
   ```
