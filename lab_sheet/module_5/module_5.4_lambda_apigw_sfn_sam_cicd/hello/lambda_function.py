import json

def lambda_handler(event, context):
    name = event.get("name", "World")
    message = f"Hello, {name}!"
    print(message)   # goes to CloudWatch Logs
    return {"statusCode": 200, "body": json.dumps({"message": message})}
