# lambda_function.py
from ingest import fetch_and_store_silver

def lambda_handler(event, context):
    return fetch_and_store_silver()