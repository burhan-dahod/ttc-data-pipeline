# lambda_function.py
from lambdas.bronze.vehicles.ingest import fetch_and_store_bronze


def lambda_handler(event, context):
  # Calls your core ingestion logic inside the cloud
  return fetch_and_store_bronze()