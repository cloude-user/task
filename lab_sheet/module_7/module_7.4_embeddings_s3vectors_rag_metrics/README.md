# Module 7.4 (M7-T4): Embeddings, Amazon S3 Vectors, RAG Design & Metrics

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** Lab 3 creates one S3 Vector Bucket with 7 tiny vectors (pennies at most) and Lab 7 deletes it. **Do NOT click Create knowledge base, Create collection, or Create database in Labs 4 & 6.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_7/module_7.4_embeddings_s3vectors_rag_metrics

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
```

---

## Lab 1: Cosine Similarity by Hand and in Code

```bash
python3 lab1_cosine.py
```
**Expected:** `cat kitten 0.99`, `cat car 0.22`, `cat pizza 0.01`, `car pizza 0.22`.

---

## Lab 2: Real Embeddings with Titan Text Embeddings V2

```bash
aws bedrock-runtime invoke-model --model-id amazon.titan-embed-text-v2:0 \
  --content-type application/json \
  --body '{"inputText":"cat","dimensions":256,"normalize":true}' \
  --cli-binary-format raw-in-base64-out out.json

python3 -c "import json;e=json.load(open('out.json'))['embedding'];print(len(e),[round(x,3) for x in e[:5]])"
python3 lab2_titan.py
```
*(If `ThrottlingException` appears because Titan V2 quota is `0`, check **Service Quotas → Amazon Bedrock → Titan Text Embeddings V2** and proceed to Lab 3 using the toy vectors.)*

---

## Lab 3: Build & Query a Vector Store (Amazon S3 Vectors)

```bash
B=corecompute-lab-m7-vectors
aws s3vectors create-vector-bucket --vector-bucket-name $B && echo "bucket created"
aws s3vectors create-index --vector-bucket-name $B --index-name words \
  --data-type float32 --dimension 3 --distance-metric cosine && echo "index created"
aws s3vectors list-indexes --vector-bucket-name $B --query 'indexes[].indexName' --output text

# Load v.json (pre-built in this folder) and query
aws s3vectors put-vectors --vector-bucket-name $B --index-name words --vectors file://v.json && echo "loaded"
aws s3vectors query-vectors --vector-bucket-name $B --index-name words \
  --query-vector '{"float32":[0.85,0.15,0.0]}' --top-k 4 --return-distance --return-metadata \
  --query 'vectors[].[key,distance]' --output text
aws s3vectors query-vectors --vector-bucket-name $B --index-name words \
  --query-vector '{"float32":[0.1,0.9,0.1]}' --top-k 2 --return-distance \
  --query 'vectors[].[key,distance]' --output text
```
*(Console: **Amazon S3 → Vector buckets → `corecompute-lab-m7-vectors`** to view the `words` index.)*

---

## Lab 4: Choose a Vector Store on AWS *(Read-Only Console Tour)*

1. Inspect **Amazon OpenSearch Service → Serverless: Collections** and **Aurora and RDS → Databases** (do **not** create anything).

| Scenario | Best Store | Why |
| :--- | :--- | :--- |
| Shop runs Aurora PostgreSQL & wants semantic product search | **Aurora PostgreSQL (`pgvector`)** | Keep relational + vector data in one database |
| News site wants keyword + semantic search at large scale | **OpenSearch Serverless** | Supports hybrid BM25 keyword + k-NN vector search |
| Archive holds billions of vectors queried a few times a day | **Amazon S3 Vectors** | Lowest storage cost for infrequent queries |
| Social app wants friend suggestions from relationships + similarity | **Amazon Neptune (Neptune Analytics)** | Combines graph relationships with vector similarity |
| Team wants full control with an open-source vector DB | **Self-managed on EC2/EKS** (e.g., Qdrant/Milvus/Chroma) | Full control over engine & tuning |

---

## Lab 5: Metrics Workshop

```bash
python3 metrics.py
```
**Expected:**
- `Model 1`: `acc=0.875 precision=0.900 recall=0.857 f1=0.878` (preferred for fraud — catches far more fraud than Model 2).
- `Model 2`: `acc=0.750 precision=0.923 recall=0.571 f1=0.706`.
- `Always says normal`: `acc=0.990` but `recall=0.000` (shows why accuracy misleads on imbalanced classes).
- `regression MAE=15.0 RMSE=17.3`.

---

## Lab 6: Design RAG & Tour Bedrock Knowledge Bases / Evaluations *(Read-Only)*

Inspect **Amazon Bedrock → Knowledge Bases** and **Amazon Bedrock → Evaluations** (do **not** click Create):
- **Managed RAG:** Amazon Bedrock Knowledge Bases + S3 (PDFs) + Titan Text Embeddings V2 + S3 Vectors / OpenSearch Serverless + monthly S3 sync + **metadata filters** (`country`) + **Bedrock Guardrails** + KMS encryption & IAM.

---

## Lab 7: Clean Up

```bash
B=corecompute-lab-m7-vectors
aws s3vectors delete-index --vector-bucket-name $B --index-name words
aws s3vectors delete-vector-bucket --vector-bucket-name $B
rm -f out.json
echo "vector buckets left: [$(aws s3vectors list-vector-buckets --query 'vectorBuckets[].vectorBucketName' --output text)]"
```
