from datetime import datetime, timezone
import zipfile
import boto3
import requests
import os
from dotenv import load_dotenv
import tempfile

load_dotenv()

s3_client = boto3.client("s3")

# Read from environment variables
S3_BUCKET_NAME = os.getenv("BRONZE_BUCKET_NAME")

if not S3_BUCKET_NAME:
    raise ValueError("CRITICAL: BRONZE_BUCKET_NAME environment variable is not set!")


def fetch_and_store_bronze():
    # Toronto Open Data CKAN API configuration
    base_url = "https://ckan0.cf.opendata.inter.prod-toronto.ca"
    package_url = f"{base_url}/api/3/action/package_show"
    params = {"id": "surface-routes-and-schedules-for-bustime"}

    # Fetch dataset metadata from Toronto Open Data API first
    print("Fetching dataset metadata from Toronto Open Data API...")
    pkg_response = requests.get(package_url, params=params)
    pkg_response.raise_for_status()
    package_data = pkg_response.json()

    # Extract the package modification timestamp as our unique feed version identifier
    # Example metadata_modified: "2026-11-10T14:30:00.123456" -> feed_version: "20261110"
    metadata_modified = package_data["result"].get("metadata_modified")
    if metadata_modified:
        feed_version = metadata_modified.split("T")[0].replace("-", "")
    else:
        # Fallback to current UTC date if metadata timestamp is missing
        feed_version = datetime.now(timezone.utc).strftime("%Y%m%d")

    target_prefix = f"static-gtfs/feed_version={feed_version}/"

    # Check S3 state: If this feed version already exists, exit early
    print(f"Checking if feed version {feed_version} already exists in s3://{S3_BUCKET_NAME}/{target_prefix}...")
    existing_objects = s3_client.list_objects_v2(
        Bucket=S3_BUCKET_NAME, 
        Prefix=target_prefix, 
        MaxKeys=1
    )
    
    if "Contents" in existing_objects:
        print(f"Feed version {feed_version} already exists in Bronze. Skipping download and processing.")
        return {
            "statusCode": 200,
            "has_new_feed": False,
            "feed_version": feed_version,
            "body": f"Feed version {feed_version} is already up to date."
        }

    print(f"New feed version detected: {feed_version}. Proceeding with download...")

    # Locate the zip resource URL
    zip_file_url = None
    for resource in package_data["result"]["resources"]:
        if (
            resource.get("format", "").lower() == "zip"
            or "zip" in resource.get("url", "").lower()
        ):
            zip_file_url = resource["url"]
            break

    if not zip_file_url:
        raise ValueError(
            "Could not locate a valid GTFS zip resource URL in the CKAN package."
        )

    # Stream download directly to Lambda's local /tmp directory to avoid RAM spikes
    local_zip_path = os.path.join(tempfile.gettempdir(), "surfacegtfs.zip")
    print(f"Downloading static GTFS zip to {local_zip_path}...")
    with requests.get(zip_file_url, stream=True) as r:
        r.raise_for_status()
        with open(local_zip_path, "wb") as f:
            for chunk in r.iter_content(chunk_size=8192):
                f.write(chunk)

    # Define core relational GTFS text files to extract
    required_files = {
        "stops.txt",
        "routes.txt",
        "trips.txt",
        "stop_times.txt",
        "calendar.txt",
        "feed_info.txt"
    }

    # Read and stream files directly into versioned S3 partitions
    with zipfile.ZipFile(local_zip_path, "r") as z:
        for filename in z.namelist():
            base_filename = filename.split("/")[-1]

            if base_filename in required_files:
                s3_key = f"{target_prefix}{base_filename}"
                print(f"Uploading {base_filename} to s3://{S3_BUCKET_NAME}/{s3_key}")

                with z.open(filename) as f_in:
                    s3_client.put_object(
                        Bucket=S3_BUCKET_NAME, 
                        Key=s3_key, 
                        Body=f_in
                    )

    # Clean up local temp file
    if os.path.exists(local_zip_path):
        os.remove(local_zip_path)

    return {
        "statusCode": 200,
        "has_new_feed": True,
        "feed_version": feed_version,
        "s3_key": f"{target_prefix}feed_info.txt",
        "body": f"Successfully ingested static GTFS feed version: {feed_version}"
    }

if __name__ == "__main__":
    fetch_and_store_bronze()