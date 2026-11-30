import json
import boto3
from botocore.exceptions import ClientError

sqs = boto3.client("sqs")
url = sqs.get_queue_url(QueueName="corecompute-lab-orders")["QueueUrl"]
table = boto3.resource("dynamodb").Table("corecompute-lab-processed-orders")

def save(order):
    table.put_item(
        Item={"orderId": order["orderId"], "status": "PROCESSED"},
        ConditionExpression="attribute_not_exists(orderId)"
    )

while True:
    resp = sqs.receive_message(
        QueueUrl=url,
        MaxNumberOfMessages=10,
        WaitTimeSeconds=20   # long polling
    )
    messages = resp.get("Messages", [])
    if not messages:
        print("Queue empty, stopping.")
        break
    for m in messages:
        try:
            order = json.loads(m["Body"])
            save(order)
            print("Saved order", order["orderId"])
        except ClientError as e:
            if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
            print("Duplicate order", order["orderId"], "- already saved")
        except (ValueError, KeyError):
            print("Bad message, leaving it for the DLQ:", m["Body"][:30])
            continue
        sqs.delete_message(QueueUrl=url, ReceiptHandle=m["ReceiptHandle"])
