import json

def lambda_handler(event, context):
    name = event.get("name", "world")
    print(f"hello {name}")
    if name == "error":
        print("ERROR something went wrong")
    return {"message": f"Hello, {name}!"}
