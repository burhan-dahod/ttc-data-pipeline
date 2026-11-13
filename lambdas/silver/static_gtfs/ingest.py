from datetime import datetime, timezone
import io
import os
import boto3
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq

s3_client = boto3.client("s3")

# Read from environment variables
BRONZE_BUCKET_NAME = os.getenv("BRONZE_BUCKET_NAME")
SILVER_BUCKET_NAME = os.getenv("SILVER_BUCKET_NAME")

if not BRONZE_BUCKET_NAME or not SILVER_BUCKET_NAME:
    raise ValueError("CRITICAL: Both BRONZE_BUCKET_NAME and SILVER_BUCKET_NAME environment variables must be set!")

TARGET_FILES = {
    "stops.txt",
    "routes.txt",
    "trips.txt",
    "stop_times.txt",
    "calendar.txt",
}

def clean_gtfs_dataframe(filename: str, df: pd.DataFrame) -> pd.DataFrame:
    string_columns = {
        "stops.txt": ["stop_id", "stop_code", "zone_id", "parent_station"],
        "routes.txt": ["route_id", "agency_id", "route_short_name", "route_long_name"],
        "trips.txt": ["route_id", "service_id", "trip_id", "trip_headsign", "block_id", "shape_id"],
        "stop_times.txt": ["trip_id", "stop_id", "stop_headsign"],
        "calendar.txt": ["service_id"]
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

    return df

def fetch_and_store_silver():
    now = datetime.now(timezone.utc)
    current_year = now.strftime("%Y")
    current_month = now.strftime("%m")

    bronze_prefix = f"static-gtfs/year={current_year}/month={current_month}/"
    print(f"Checking raw files under s3://{BRONZE_BUCKET_NAME}/{bronze_prefix}...")

    response = s3_client.list_objects_v2(Bucket=BRONZE_BUCKET_NAME, Prefix=bronze_prefix)

    if "Contents" not in response:
        print(f"No raw static GTFS files found yet under s3://{BRONZE_BUCKET_NAME}/{bronze_prefix}")
        return {"statusCode": 200, "body": "No files found yet."}

    # Extract filenames currently present in Bronze
    found_files = {obj["Key"].split("/")[-1] for obj in response["Contents"]}

    # GUARD CHECK: Verify if ALL required target files are present
    missing_files = TARGET_FILES - found_files
    if missing_files:
        print(f"Guard Check Active: Waiting for all files. Missing: {missing_files}. Exiting safely without processing.")
        return {"statusCode": 200, "body": f"Pending files: {missing_files}"}

    print("Guard Check Passed: All required static GTFS files are present. Beginning Silver transformation...")
    for obj in response["Contents"]:
        s3_key = obj["Key"]
        base_filename = s3_key.split("/")[-1]

        if base_filename in TARGET_FILES:
            print(f"Processing {base_filename}...")

            file_obj = s3_client.get_object(Bucket=BRONZE_BUCKET_NAME, Key=s3_key)
            file_content = file_obj["Body"].read()

            df = pd.read_csv(io.BytesIO(file_content), low_memory=False)
            df = df.dropna(how="all")
            df = clean_gtfs_dataframe(base_filename, df)

            table = pa.Table.from_pandas(df)

            file_name_parquet = base_filename.replace(".txt", ".parquet")
            silver_key = f"static-gtfs/year={current_year}/month={current_month}/{file_name_parquet}"

            parquet_buffer = io.BytesIO()
            pq.write_table(table, parquet_buffer, compression="SNAPPY")
            parquet_buffer.seek(0)

            print(f"Uploading cleaned Parquet to s3://{SILVER_BUCKET_NAME}/{silver_key}")
            s3_client.put_object(
                Bucket=SILVER_BUCKET_NAME,
                Key=silver_key,
                Body=parquet_buffer.getvalue()
            )

    return {
        "statusCode": 200,
        "body": f"Successfully processed static GTFS files to Silver."
    }

if __name__ == "__main__":
    fetch_and_store_silver()