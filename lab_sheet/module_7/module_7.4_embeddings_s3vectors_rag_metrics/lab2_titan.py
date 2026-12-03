import json
import boto3

client = boto3.client("bedrock-runtime", region_name="us-east-1")


def embed(text):
    resp = client.invoke_model(
        modelId="amazon.titan-embed-text-v2:0",
        body=json.dumps({"inputText": text, "dimensions": 256, "normalize": True}),
    )
    return json.loads(resp["body"].read())["embedding"]


cat_vec = embed("cat")
print("cat dims:", len(cat_vec), "first 5:", [round(x, 3) for x in cat_vec[:5]])

q = embed("feline")
for word in ["cat", "dog", "car", "pizza"]:
    sim = round(sum(a * b for a, b in zip(q, embed(word))), 2)
    print("feline vs", word, sim)
