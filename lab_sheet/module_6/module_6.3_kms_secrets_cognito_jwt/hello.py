import json


def lambda_handler(event, context):
    claims = event["requestContext"]["authorizer"]["jwt"]["claims"]
    name = claims.get("username", "unknown")
    return {"statusCode": 200, "body": json.dumps({"message": "Hello, " + name})}
