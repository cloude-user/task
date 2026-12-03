import time


def lambda_handler(event, context):
    time.sleep(2)  # longer than the 1-second timeout
    return {"message": "hello, slow world"}
