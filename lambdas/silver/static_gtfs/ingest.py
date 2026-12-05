# ---
# jupyter:
#   jupytext:
#     cell_metadata_filter: -all
#     formats: ipynb,py:percent
#     text_representation:
#       extension: .py
#       format_name: percent
#       format_version: '1.3'
#       jupytext_version: 1.19.6
#   kernelspec:
#     display_name: venv (3.11.9)
#     language: python
#     name: python3
# ---

# %%
from datetime import datetime, timezone
import io
import os
import boto3
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from urllib.parse import unquote
from botocore.exceptions import ClientError

# %%
s3_client = boto3.client("s3")

glue_client = boto3.client("glue", region_name=os.getenv("AWS_REGION", "us-east-2"))
GLUE_SILVER_DATABASE_NAME = os.getenv("GLUE_SILVER_DATABASE_NAME", "ttc_silver_db")
PARTITIONED_SILVER_TABLES = ["stops", "stop_times", "trips", "routes", "calendar"]

# %%
# Read from environment variables
BRONZE_BUCKET_NAME = os.getenv("BRONZE_BUCKET_NAME")
SILVER_BUCKET_NAME = os.getenv("SILVER_BUCKET_NAME")

# %%
if not BRONZE_BUCKET_NAME or not SILVER_BUCKET_NAME:
    raise ValueError("CRITICAL: Both BRONZE_BUCKET_NAME and SILVER_BUCKET_NAME environment variables must be set!")

# %%
TARGET_FILES = {
    "stops.txt",
    "routes.txt",
    "trips.txt",
    "stop_times.txt",
    "calendar.txt",
    "feed_info.txt"
}

# %%
def register_silver_partitions(silver_bucket: str, official_feed_version: str, database_name: str = GLUE_SILVER_DATABASE_NAME) -> None:
    """Registers the new feed_version partition across partitioned Silver Glue tables."""
    for table_name in PARTITIONED_SILVER_TABLES:
        table = glue_client.get_table(DatabaseName=database_name, Name=table_name)["Table"]
        sd = table["StorageDescriptor"]

        partition_input = {
            "Values": [official_feed_version],
            "StorageDescriptor": {
                "Columns": sd["Columns"],
                "Location": f"s3://{silver_bucket}/{table_name}/feed_version={official_feed_version}/",
                "InputFormat": sd["InputFormat"],
                "OutputFormat": sd["OutputFormat"],
                "SerdeInfo": sd["SerdeInfo"],
                "Compressed": sd.get("Compressed", False),
                "Parameters": sd.get("Parameters", {}),
            },
        }

        try:
            resp = glue_client.batch_create_partition(
                DatabaseName=database_name,
                TableName=table_name,
                PartitionInputList=[partition_input],
            )
            for err in resp.get("Errors", []):
                err_code = err.get("ErrorDetail", {}).get("ErrorCode", "")
                if err_code != "AlreadyExistsException":
                    raise RuntimeError(
                        f"Glue partition error for {table_name} ({official_feed_version}): {err}"
                    )
            print(f"Registered partition feed_version={official_feed_version} on {database_name}.{table_name}")
        except ClientError as exc:
            if exc.response.get("Error", {}).get("Code") != "AlreadyExistsException":
                raise


# %%
def clean_gtfs_dataframe(filename: str, df: pd.DataFrame) -> pd.DataFrame:
    string_columns = {
        "stops.txt": ["stop_id", "stop_code", "zone_id", "parent_station"],
        "routes.txt": ["route_id", "agency_id", "route_short_name", "route_long_name"],
        "trips.txt": ["route_id", "service_id", "trip_id", "trip_headsign", "block_id", "shape_id"],
        "stop_times.txt": ["trip_id", "stop_id", "stop_headsign"],
        "calendar.txt": ["service_id"],
        "feed_info.txt": ["feed_publisher_name", "feed_publisher_url", "feed_lang", "feed_version"]
    }

    if filename in string_columns:
        for col in string_columns[filename]:
            if col in df.columns:
                df[col] = df[col].astype("string").str.strip()

    if filename == "stops.txt":
        for col in ["stop_lat", "stop_lon"]:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors="coerce")
        if "location_type" in df.columns:
            df["location_type"] = pd.to_numeric(df["location_type"], errors="coerce").astype("Int64")

    if filename == "stop_times.txt":
        if "stop_sequence" in df.columns:
            df["stop_sequence"] = pd.to_numeric(df["stop_sequence"], errors="coerce").astype("Int64")
        if "shape_dist_traveled" in df.columns:
            df["shape_dist_traveled"] = pd.to_numeric(df["shape_dist_traveled"], errors="coerce")

    if filename == "routes.txt":
        if "route_type" in df.columns:
            df["route_type"] = pd.to_numeric(df["route_type"], errors="coerce").astype("Int64")

    if filename == "trips.txt":
        if "direction_id" in df.columns:
            df["direction_id"] = pd.to_numeric(df["direction_id"], errors="coerce").astype("Int64")

    if filename == "calendar.txt":
        for date_col in ["start_date", "end_date"]:
            if date_col in df.columns:
                df[date_col] = pd.to_datetime(df[date_col].astype(str), format="%Y%m%d", errors="coerce")
        
        day_columns = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        for day in day_columns:
            if day in df.columns:
                df[day] = pd.to_numeric(df[day], errors="coerce").astype("Int64")

    if filename == "feed_info.txt":
        for date_col in ["feed_start_date", "feed_end_date"]:
            if date_col in df.columns:
                df[date_col] = pd.to_datetime(df[date_col].astype(str), format="%Y%m%d", errors="coerce").dt.date

    return df

# %%
def update_feed_registry(silver_bucket: str, official_feed_version: str, start_date, end_date):
    """Updates or creates the master dim_feed_versions registry parquet file."""
    registry_key = "dim_feed_versions/feed_registry.parquet"
    
    new_row = pd.DataFrame([{
        "feed_version": official_feed_version,
        "feed_start_date": pd.to_datetime(start_date),
        "feed_end_date": pd.to_datetime(end_date),
        "processed_timestamp": datetime.now(timezone.utc)
    }])

    try:
        # Try reading existing registry from Silver
        obj = s3_client.get_object(Bucket=silver_bucket, Key=registry_key)
        df_registry = pd.read_parquet(io.BytesIO(obj["Body"].read()))
        
        # Check if version already exists to prevent duplicate rows
        if official_feed_version in df_registry["feed_version"].values:
            print(f"Feed version {official_feed_version} already exists in registry.")
            return

        df_registry = pd.concat([df_registry, new_row], ignore_index=True)
    except s3_client.exceptions.NoSuchKey:
        print("Registry not found. Creating a new dim_feed_versions registry...")
        df_registry = new_row

    # Write updated registry back to Silver
    registry_buffer = io.BytesIO()
    df_registry.to_parquet(registry_buffer, engine="pyarrow", index=False)
    registry_buffer.seek(0)

    s3_client.put_object(
        Bucket=silver_bucket,
        Key=registry_key,
        Body=registry_buffer.getvalue()
    )
    print(f"Successfully updated registry at s3://{silver_bucket}/{registry_key}")


# %%
def process_bronze_feed_event(event):
    """Processes only the specific feed version folder triggered by the S3 event."""
    try:
        if "s3_key" in event and event["s3_key"]:
            raw_key = event["s3_key"]
        elif "Records" in event:
            raw_key = event["Records"][0]["s3"]["object"]["key"]
        elif "detail" in event:
            raw_key = event["detail"]["object"]["key"]
        else:
            raise ValueError(f"Unsupported event format: {list(event.keys())}")
        
        s3_object_key = unquote(raw_key)  # Decodes %3D back to =
        
        path_parts = s3_object_key.split("/")
        if len(path_parts) < 3:
            print(f"Key format unexpected: {s3_object_key}. Skipping.")
            return {"statusCode": 200, "processed": False, "body": "Skipped invalid key format."}
            
        folder_path = f"{path_parts[0]}/{path_parts[1]}/"
        print(f"Triggered by file: {s3_object_key} -> Targeting folder: {folder_path}")

        # List files in this specific Bronze feed folder to verify completeness
        response = s3_client.list_objects_v2(Bucket=BRONZE_BUCKET_NAME, Prefix=folder_path)
        if "Contents" not in response:
            print(f"No files found under {folder_path}")
            return {"statusCode": 200, "processed": False, "body": "No files found."}

        found_files = {obj["Key"].split("/")[-1] for obj in response["Contents"]}

        # GUARD CHECK: Ensure all required static files have landed before transforming
        missing_files = TARGET_FILES - found_files
        if missing_files:
            print(f"Guard Check Active: Waiting for all files in {folder_path}. Missing: {missing_files}")
            return {"statusCode": 200, "processed": False, "body": f"Pending files: {missing_files}"}

        print(f"Guard Check Passed for {folder_path}. Processing feed...")

        # Read feed_info.txt first to get the official feed_version string (e.g., S1000544)
        feed_info_key = f"{folder_path}feed_info.txt"
        obj_feed = s3_client.get_object(Bucket=BRONZE_BUCKET_NAME, Key=feed_info_key)
        df_feed_raw = pd.read_csv(io.BytesIO(obj_feed["Body"].read()))
        df_feed_cleaned = clean_gtfs_dataframe("feed_info.txt", df_feed_raw)

        official_feed_version = str(df_feed_cleaned.loc[0, "feed_version"]).strip()
        feed_start_date = df_feed_cleaned.loc[0, "feed_start_date"]
        feed_end_date = df_feed_cleaned.loc[0, "feed_end_date"]

        print(f"Extracted Official Feed Version: {official_feed_version} ({feed_start_date} to {feed_end_date})")

        # Process and write each target file to Silver using the official feed version partition
        for filename in TARGET_FILES:
            file_key = f"{folder_path}{filename}"
            file_obj = s3_client.get_object(Bucket=BRONZE_BUCKET_NAME, Key=file_key)
            
            df = pd.read_csv(io.BytesIO(file_obj["Body"].read()), low_memory=False)
            df = df.dropna(how="all")
            df = clean_gtfs_dataframe(filename, df)

            table = pa.Table.from_pandas(df)

            table_name = filename.replace(".txt", "")
            silver_key = f"{table_name}/feed_version={official_feed_version}/part-000.parquet"

            parquet_buffer = io.BytesIO()
            pq.write_table(table, parquet_buffer, compression="SNAPPY")
            parquet_buffer.seek(0)

            print(f"Uploading to s3://{SILVER_BUCKET_NAME}/{silver_key}")
            s3_client.put_object(
                Bucket=SILVER_BUCKET_NAME,
                Key=silver_key,
                Body=parquet_buffer.getvalue()
            )

        # Update the centralized registry table
        update_feed_registry(SILVER_BUCKET_NAME, official_feed_version, feed_start_date, feed_end_date)

        # Register the new feed_version partition in Glue for Athena querying
        register_silver_partitions(SILVER_BUCKET_NAME, official_feed_version)

        return {
            "statusCode": 200,
            "processed": True, 
            "body": f"Successfully processed feed version {official_feed_version} to Silver."
        }

    except Exception as e:
        print(f"ERROR processing S3 event: {str(e)}")
        raise e

# %%
if __name__ == "__main__":
    class MockContext:
        aws_request_id = "local-test"
        
    mock_event = {
        "Records": [{
            "s3": {
                "bucket": {"name": BRONZE_BUCKET_NAME},
                "object": {"key": "static-gtfs/feed_version=20261103/stops.txt"}
            }
        }]
    }
    print("running mock...")
    process_bronze_feed_event(mock_event)
