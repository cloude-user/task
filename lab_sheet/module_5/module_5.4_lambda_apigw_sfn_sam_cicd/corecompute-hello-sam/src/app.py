import json

def lambda_handler(event, context):
    query = event.get("queryStringParameters") or {}
    name = query.get("name", event.get("name", "World"))
    message = f"Hello, {name}!"
    print(message)
    return {"statusCode": 200, "body": json.dumps({"message": message})}
