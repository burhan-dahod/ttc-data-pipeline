from datetime import datetime, timezone
import json
import boto3
from dotenv import load_dotenv
import os

load_dotenv()

# Read from environment variables
S3_BUCKET_NAME = os.getenv("BRONZE_BUCKET_NAME")

if not S3_BUCKET_NAME:
    raise ValueError("CRITICAL: BRONZE_BUCKET_NAME environment variable is not set!")

# Initialize the S3 client
s3_client = boto3.client("s3", region_name="us-east-2")


def read_latest_bronze_file():
  try:
    # 1. Generate today's partition prefix path
    now = datetime.now(timezone.utc)
    prefix = f"vehicles/year={now.year}/month={now.month:02d}/day={now.day:02d}/"

    print(f"Listing objects in s3://{S3_BUCKET_NAME}/{prefix}...")

    # 2. List objects under today's partition folder
    response = s3_client.list_objects_v2(Bucket=S3_BUCKET_NAME, Prefix=prefix)

    if "Contents" not in response:
      print("No files found under today's partition.")
      return

    # Sort files by LastModified to grab the most recent one
    files = sorted(response["Contents"], key=lambda x: x["LastModified"])
    latest_file_key = files[-1]["Key"]

    print(f"Fetching latest file: {latest_file_key}\n")

    # 3. Download and read the file content from S3
    obj = s3_client.get_object(Bucket=S3_BUCKET_NAME, Key=latest_file_key)
    file_content = obj["Body"].read().decode("utf-8")
    data = json.loads(file_content)

    # 4. Print summary and sample entities
    print("--- Successfully Read from S3 Bronze Layer ---")
    print(f"GTFS-RT Version: {data.get('header', {}).get('gtfsRealtimeVersion')}")
    print(f"Server Timestamp: {data.get('header', {}).get('timestamp')}")
    print(f"Total Entities Count: {len(data.get('entity', []))}")
    print("\nFirst Entity Sample:")
    if data.get("entity"):
      print(json.dumps(data["entity"][0], indent=2))

  except Exception as e:
    print(f"Error reading from S3: {e}")


if __name__ == "__main__":
  read_latest_bronze_file()