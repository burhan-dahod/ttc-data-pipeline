# lambda_function.py
from ingest import process_bronze_vehicles_event


def lambda_handler(event, context):
  return process_bronze_vehicles_event(event)