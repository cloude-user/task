import json
import os
import boto3

table = boto3.resource("dynamodb").Table(os.environ["TABLE"])
sm = boto3.client("secretsmanager")


def reply(code, body):
    return {
        "statusCode": code,
        "headers": {"content-type": "application/json"},
        "body": json.dumps(body),
    }


def handler(event, context):
    method = event["requestContext"]["http"]["method"]
    path = event["rawPath"]
    if path == "/secret-check":
        s = sm.get_secret_value(SecretId=os.environ["SECRET"])["SecretString"]
        return reply(200, {"secret_found": True, "length": len(s)})
    if method == "POST":
        b = json.loads(event.get("body") or "{}")
        table.put_item(Item={"id": b["id"], "name": b.get("name", "")})
        return reply(201, {"saved": b["id"]})
    item = table.get_item(Key={"id": event["pathParameters"]["id"]}).get("Item")
    if not item:
        return reply(404, {"error": "not found"})
    return reply(200, item)
