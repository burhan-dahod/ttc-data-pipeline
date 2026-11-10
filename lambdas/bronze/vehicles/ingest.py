from datetime import datetime, timezone
import json
import boto3
from google.protobuf.json_format import MessageToDict
from google.transit import gtfs_realtime_pb2
import requests
from dotenv import load_dotenv
import os

load_dotenv()

# Read from environment variables
S3_BUCKET_NAME = os.getenv("BRONZE_BUCKET_NAME")

if not S3_BUCKET_NAME:
    raise ValueError("CRITICAL: BRONZE_BUCKET_NAME environment variable is not set!")

# Official TTC GTFS-RT Vehicle Positions endpoint
TTC_VEHICLE_POSITIONS_URL = "https://bustime.ttc.ca/gtfsrt/vehicles"

# Initialize the S3 client
s3_client = boto3.client("s3", region_name="us-east-2")


def fetch_and_store_bronze():
  try:
    print("Fetching live TTC GTFS-RT feed...")
    response = requests.get(TTC_VEHICLE_POSITIONS_URL, timeout=15)
    response.raise_for_status()

    # Parse binary protobuf data into a Protocol Buffer message object
    feed = gtfs_realtime_pb2.FeedMessage()
    feed.ParseFromString(response.content)

    # Convert the message directly to a complete Python dictionary
    payload = MessageToDict(feed)

    # Define S3 Partition Key Path: year=YYYY/month=MM/day=DD/
    now = datetime.now(timezone.utc)
    s3_key = (
        f"vehicles/"
        f"year={now.year}/month={now.month:02d}/day={now.day:02d}/"
        f"ttc_vehicles_{int(now.timestamp())}.json"
    )

    # Serialize full JSON payload and upload directly to S3
    json_data = json.dumps(payload, indent=2)
    s3_client.put_object(
        Bucket=S3_BUCKET_NAME,
        Key=s3_key,
        Body=json_data,
        ContentType="application/json",
    )

    entity_count = len(payload.get("entity", []))
    print(
        f"[{now.strftime('%Y-%m-%d %H:%M:%S' )}] Success: Uploaded full raw"
        f" feed ({entity_count} entities) to s3://{S3_BUCKET_NAME}/{s3_key}"
    )

  except Exception as e:
    now_err = datetime.now(timezone.utc)
    print(
        f"[{now_err.strftime('%Y-%m-%d %H:%M:%S' )}] Error during"
        f" S3 Bronze ingestion: {e}"
    )


if __name__ == "__main__":
  fetch_and_store_bronze()