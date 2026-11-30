import sys
import json
import time
import random
import boto3
import valkey

r = valkey.Valkey(host=sys.argv[1], port=6379, ssl=True, decode_responses=True)
table = boto3.resource("dynamodb", region_name="us-east-1").Table("corecompute-lab-customer-orders")

def get_order(cust, date):
    k = f"order:{cust}:{date}"
    cached = r.get(k)
    if cached is not None:
        return json.loads(cached), "HIT "
    item = table.get_item(Key={"customerId": cust, "orderDate": date}).get("Item")
    if item:
        r.set(k, json.dumps(item, default=str), ex=300 + random.randint(0, 60))
    return item, "MISS"

for i in range(3):
    start = time.perf_counter()
    item, source = get_order("c-101", "2026-10-02")
    ms = (time.perf_counter() - start) * 1000
    print(f"{source} {ms:7.1f} ms {item}")

print("TTL left:", r.ttl("order:c-101:2026-10-02"), "s")
