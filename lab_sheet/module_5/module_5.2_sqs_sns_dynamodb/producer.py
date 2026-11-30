import json
import boto3

sqs = boto3.client("sqs")
url = sqs.get_queue_url(QueueName="corecompute-lab-orders")["QueueUrl"]
entries = [
    {"Id": str(i), "MessageBody": json.dumps({"orderId": 200 + i})}
    for i in range(5)
]
resp = sqs.send_message_batch(QueueUrl=url, Entries=entries)
print("Sent", len(resp["Successful"]), "messages in one API call")
