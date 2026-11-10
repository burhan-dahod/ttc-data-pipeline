from datetime import datetime, timezone
import zipfile
import boto3
import requests
import os
from dotenv import load_dotenv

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

  # Query the CKAN package endpoint to get the direct download URL for the zip file
  print("Fetching dataset metadata from Toronto Open Data API...")
  pkg_response = requests.get(package_url, params=params)
  pkg_response.raise_for_status()
  package_data = pkg_response.json()

  zip_file_url = None
  for resource in package_data["result"]["resources"]:
    # Identify the zip resource from the package resources list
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
  local_zip_path = "/tmp/surfacegtfs.zip"
  print(f"Downloading static GTFS zip to {local_zip_path}...")
  with requests.get(zip_file_url, stream=True) as r:
    r.raise_for_status()
    with open(local_zip_path, "wb") as f:
      for chunk in r.iter_content(chunk_size=8192):
        f.write(chunk)

  # Generate dynamic UTC year and month partition strings
  now = datetime.now(timezone.utc)
  current_year = now.strftime("%Y")
  current_month = now.strftime("%m")

  # Define core relational GTFS text files to extract
  required_files = {
      "stops.txt",
      "routes.txt",
      "trips.txt",
      "stop_times.txt",
      "calendar.txt",
  }

  # Read and stream files directly from disk
  with zipfile.ZipFile(local_zip_path, "r") as z:
    for filename in z.namelist():
      base_filename = filename.split("/")[-1]

      if base_filename in required_files:
        s3_key = f"static-gtfs/year={current_year}/month={current_month}/{base_filename}"
        print(f"Uploading {base_filename} to s3://{S3_BUCKET_NAME}/{s3_key}")

        with z.open(filename) as f_in:
          s3_client.put_object(Bucket=S3_BUCKET_NAME, Key=s3_key, Body=f_in)

  # Clean up local temp file
  if os.path.exists(local_zip_path):
    os.remove(local_zip_path)

  return {
      "statusCode": 200,
      "body": (
          f"Successfully ingested static GTFS files for {current_year}-{current_month}"
      ),
  }

if __name__ == "__main__":
  fetch_and_store_bronze()