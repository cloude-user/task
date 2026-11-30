import boto3
from boto3.dynamodb.conditions import Key

table = boto3.resource("dynamodb").Table("corecompute-lab-customer-orders")
orders = [
    ("c-101", "2026-09-28", 120, "SHIPPED"),
    ("c-101", "2026-10-01", 250, "PLACED"),
    ("c-101", "2026-10-02", 80, "PLACED"),
    ("c-102", "2026-10-01", 400, "SHIPPED"),
    ("c-102", "2026-10-03", 60, "CANCELLED"),
    ("c-103", "2026-10-02", 999, "PLACED"),
]

with table.batch_writer() as batch:   # groups puts into batches of 25
    for cust, date, total, status in orders:
        batch.put_item(Item={
            "customerId": cust,
            "orderDate": date,
            "total": total,
            "status": status
        })
print("Loaded", len(orders), "orders")

key = {"customerId": "c-101", "orderDate": "2026-10-01"}
item = table.get_item(Key=key).get("Item")
print("GET ", item["customerId"], item["orderDate"], item["status"], item["total"])

table.update_item(
    Key=key,
    UpdateExpression="SET #s = :s, #t = #t + :extra",
    ExpressionAttributeNames={"#s": "status", "#t": "total"},
    ExpressionAttributeValues={":s": "SHIPPED", ":extra": 5}
)
item = table.get_item(Key=key)["Item"]
print("UPDATE ", item["orderDate"], "->", item["status"], item["total"])

cond = Key("customerId").eq("c-101") & Key("orderDate").begins_with("2026-10")
resp = table.query(KeyConditionExpression=cond)
items = resp["Items"]
while "LastEvaluatedKey" in resp:
    resp = table.query(
        KeyConditionExpression=cond,
        ExclusiveStartKey=resp["LastEvaluatedKey"]
    )
    items += resp["Items"]
print("QUERY ", [(i["orderDate"], i["status"]) for i in items])

resp = table.query(
    IndexName="status-index",
    KeyConditionExpression=Key("status").eq("PLACED")
)
print("GSI ", [(i["customerId"], i["orderDate"]) for i in resp["Items"]])

table.delete_item(Key={"customerId": "c-103", "orderDate": "2026-10-02"})
print("DELETE c-103 2026-10-02")
