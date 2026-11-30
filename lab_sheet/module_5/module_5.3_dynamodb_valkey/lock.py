import boto3
from botocore.exceptions import ClientError

table = boto3.resource("dynamodb").Table("corecompute-lab-customer-orders")
key = {"customerId": "c-102", "orderDate": "2026-10-01"}

table.update_item(
    Key=key,
    UpdateExpression="SET #v = :one",
    ExpressionAttributeNames={"#v": "version"},
    ExpressionAttributeValues={":one": 1}
)
print("Start: version 1")

def save(new_total, seen_version):
    table.update_item(
        Key=key,
        UpdateExpression="SET #t = :t, #v = #v + :one",
        ConditionExpression="#v = :seen",
        ExpressionAttributeNames={"#t": "total", "#v": "version"},
        ExpressionAttributeValues={":t": new_total, ":seen": seen_version, ":one": 1}
    )

save(450, 1)
print("Writer A saved total 450 (version 1 -> 2)")

try:
    save(500, 1)   # B still thinks the version is 1
    print("Writer B saved")
except ClientError as e:
    print("Writer B rejected:", e.response["Error"]["Code"])

item = table.get_item(Key=key)["Item"]
print("Final: ", "total", item["total"], "version", item["version"])
