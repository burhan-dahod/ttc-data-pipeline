# ---
# jupyter:
#   jupytext:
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
from datetime import datetime, timedelta, timezone
import json
import os
import re
from zoneinfo import ZoneInfo

import boto3
import numpy as np
import pandas as pd
import pyarrow as pa
import pyarrow.dataset as ds
import pyarrow.parquet as pq
from botocore.exceptions import ClientError

# %%

TORONTO_TZ = ZoneInfo("America/Toronto")
FILE_EPOCH_RE = re.compile(r"ttc_vehicles_(\d+)\.json$")

s3_client = boto3.client("s3")
glue_client = boto3.client("glue", region_name=os.getenv("AWS_REGION", "us-east-2"))
region = os.environ.get("AWS_REGION_NAME") or os.environ.get("AWS_REGION", "us-east-2")

BRONZE_BUCKET_NAME = os.getenv(
    "BRONZE_BUCKET_NAME", "ttc-data-bronze-951928130946-us-east-2-an"
)
SILVER_BUCKET_NAME = os.getenv("SILVER_BUCKET_NAME")
GLUE_SILVER_DATABASE_NAME = os.getenv("GLUE_SILVER_DATABASE_NAME", "ttc_silver_db")

# %%
if not BRONZE_BUCKET_NAME or not SILVER_BUCKET_NAME:
  raise ValueError(
      "CRITICAL: Both BRONZE_BUCKET_NAME and SILVER_BUCKET_NAME environment"
      " variables must be set!"
  )


# %%
def load_glue_parquet_df(table_name, database_name= None, region_name = None) -> "pd.DataFrame":
    db = database_name or os.environ.get("GLUE_SILVER_DB", "ttc_silver_db")
    region = region_name or os.environ.get("AWS_REGION", "us-east-2")

    glue = boto3.client("glue", region_name=region)
    table = glue.get_table(DatabaseName=db, Name=table_name)["Table"]
    s3_location = table["StorageDescriptor"]["Location"].rstrip("/")

    # Enable Hive partitioning when the Glue table defines partition keys (e.g., feed_version)
    partitioning = "hive" if table.get("PartitionKeys") else None
    dataset = ds.dataset(s3_location, format="parquet", partitioning=partitioning)

    return dataset.to_table().to_pandas()

# # Load the static_gtfs lookup tables from Glue database
# stops_df = load_glue_parquet_df("stops")
# dim_feed_versions_df = load_glue_parquet_df("dim_feed_versions")


# %%
def clean_str(val):
    if val is None:
        return None
    s = str(val).strip()
    return s if s != "" else None


# %%
def haversine_meters(lat1, lon1, lat2, lon2):
    r = 6_371_000.0
    lat1_r, lon1_r, lat2_r, lon2_r = map(
        np.radians,
        [lat1, lon1, lat2, lon2],
    )
    dlat = lat2_r - lat1_r
    dlon = lon2_r - lon1_r
    a = np.sin(dlat / 2.0) ** 2 + np.cos(lat1_r) * np.cos(lat2_r) * (np.sin(dlon / 2.0) ** 2)
    return 2.0 * r * np.arcsin(np.sqrt(np.clip(a, 0.0, 1.0)))


# %%
def resolve_time_window(event: dict | None) -> tuple[int, int, list[str]]:
  """Resolves [t_start, t_end) epoch window and spanned UTC Bronze day prefixes."""
  payload = event or {}
  if "start_epoch" in payload and "end_epoch" in payload:
    t_start = int(payload["start_epoch"])
    t_end = int(payload["end_epoch"])
  else:
    now_utc = datetime.now(timezone.utc)
    end_dt = now_utc.replace(minute=0, second=0, microsecond=0)
    start_dt = end_dt - timedelta(hours=1)
    t_start = int(start_dt.timestamp())
    t_end = int(end_dt.timestamp())

  if t_end <= t_start:
    raise ValueError(
        f"Invalid window: t_end ({t_end}) must be > t_start ({t_start})"
    )

  start_dt_w = datetime.fromtimestamp(t_start, tz=timezone.utc)
  last_dt_w = datetime.fromtimestamp(max(t_start, t_end - 1), tz=timezone.utc)
  cur_day = start_dt_w.replace(hour=0, minute=0, second=0, microsecond=0)
  end_day = last_dt_w.replace(hour=0, minute=0, second=0, microsecond=0)

  prefixes = []
  while cur_day <= end_day:
    prefixes.append(
        f"vehicles/year={cur_day.year:04d}/month={cur_day.month:02d}/day={cur_day.day:02d}/"
    )
    cur_day += timedelta(days=1)

  return t_start, t_end, prefixes


# %%
def register_vehicle_partitions(silver_bucket: str, partitions: list[tuple[str, str]], table_name: str = "vehicles", database_name: str = GLUE_SILVER_DATABASE_NAME) -> None:
  """Registers or updates (silver_date, silver_hour) partitions on the Silver Glue table."""
  if not partitions:
    return

  clean_bucket = silver_bucket.removeprefix("s3://").rstrip("/")
  table = glue_client.get_table(DatabaseName=database_name, Name=table_name)["Table"]
  sd = table["StorageDescriptor"]

  for silver_date, silver_hour in sorted(set(partitions)):
    partition_input = {
        "Values": [str(silver_date), str(silver_hour)],
        "StorageDescriptor": {
            "Columns": sd["Columns"],
            "Location": (
                f"s3://{clean_bucket}/{table_name}/"
                f"silver_date={silver_date}/silver_hour={silver_hour}/"
            ),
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
        if err_code == "AlreadyExistsException":
          glue_client.update_partition(
              DatabaseName=database_name,
              TableName=table_name,
              PartitionValueList=[str(silver_date), str(silver_hour)],
              PartitionInput=partition_input,
          )
        else:
          raise RuntimeError(
              f"Glue partition error for {table_name} "
              f"(silver_date={silver_date}, silver_hour={silver_hour}): {err}"
          )
      print(
          f"Registered/updated partition silver_date={silver_date}, "
          f"silver_hour={silver_hour} on {database_name}.{table_name}"
      )
    except ClientError as exc:
      if exc.response.get("Error", {}).get("Code") == "AlreadyExistsException":
        glue_client.update_partition(
            DatabaseName=database_name,
            TableName=table_name,
            PartitionValueList=[str(silver_date), str(silver_hour)],
            PartitionInput=partition_input,
        )
      else:
        raise


# %%
def process_bronze_vehicles_event(event: dict | None = None):
  """Ingests, deduplicates, resolves stop collisions, and writes Silver vehicle Parquet."""
  try:
    t_start, t_end, prefixes = resolve_time_window(event)
    print(f"Target epoch window: [{t_start}, {t_end}) | Prefixes: {prefixes}")

    matched_keys = []
    for prefix in prefixes:
      paginator = s3_client.get_paginator("list_objects_v2")
      for page in paginator.paginate(Bucket=BRONZE_BUCKET_NAME, Prefix=prefix):
        for obj in page.get("Contents", []):
          key = obj["Key"]
          if not key.endswith(".json"):
            continue
          m = FILE_EPOCH_RE.search(key)
          if not m:
            continue
          file_epoch = int(m.group(1))
          if t_start <= file_epoch < t_end:
            matched_keys.append(key)

    matched_keys = sorted(matched_keys)
    print(f"Matched {len(matched_keys)} Bronze files in [{t_start}, {t_end})")

    records = []
    for key in matched_keys:
      file_obj = s3_client.get_object(Bucket=BRONZE_BUCKET_NAME, Key=key)
      raw_data = json.loads(file_obj["Body"].read().decode("utf-8"))

      header = raw_data.get("header", {})
      gtfs_version = clean_str(header.get("gtfsRealtimeVersion"))
      incrementality = clean_str(header.get("incrementality"))
      header_timestamp = header.get("timestamp")

      for entity in raw_data.get("entity", []):
        if "vehicle" in entity:
          v = entity["vehicle"]
          ping_ts = v.get("timestamp")
          if ping_ts is None:
            continue
          ping_ts_int = int(ping_ts)

          if not (t_start <= ping_ts_int < t_end):
            continue

          trip = v.get("trip", {})
          position = v.get("position", {})
          vehicle_info = v.get("vehicle", {})

          lat = position.get("latitude")
          lon = position.get("longitude")

          if lat is not None and lon is not None:
            if not (43.4 <= lat <= 44.1 and -80.0 <= lon <= -78.9):
              continue

          records.append({
              # Header Metadata
              "gtfs_realtime_version": gtfs_version,
              "incrementality": incrementality,
              "header_timestamp": int(header_timestamp) if header_timestamp is not None else None,

              # Entity & Vehicle Attributes
              "entity_id": clean_str(entity.get('id')),
              "vehicle_id": clean_str(vehicle_info.get('id')),
              "trip_id": clean_str(trip.get('tripId')),
              "route_id": clean_str(trip.get('routeId')),
              "trip_start_time": clean_str(trip.get('startTime')),
              "trip_start_date": clean_str(trip.get('startDate')),
              "schedule_relationship": clean_str(trip.get('scheduleRelationship')),

              # Position Attributes (Casted to float)
              "latitude": float(lat) if lat is not None else None,
              "longitude": float(lon) if lon is not None else None,
              "bearing": float(position.get('bearing')) if position.get('bearing') is not None else None,
              "speed": float(position.get('speed')) if position.get('speed') is not None else None,
              "odometer": float(position.get('odometer')) if position.get('odometer') is not None else None,

              # Status & Stop Attributes
              "current_stop_sequence": int(v.get('currentStopSequence')) if v.get('currentStopSequence') is not None else None,
              "current_status": clean_str(v.get('currentStatus')),
              "stop_id": clean_str(v.get('stopId')),
              "occupancy_status": clean_str(v.get('occupancyStatus')),
              "timestamp": int(v.get('timestamp')) if v.get('timestamp') is not None else None
          })

    df = pd.DataFrame(records)
    if not df.empty:
      df = df.dropna(subset=["vehicle_id", "timestamp"]).copy()
      df["vehicle_id"] = df["vehicle_id"].astype("string")
      df["timestamp"] = df["timestamp"].astype("int64")
      df["current_stop_sequence"] = pd.to_numeric(
          df["current_stop_sequence"], errors="coerce"
      ).astype("Int32")
      for col in [
          "entity_id",
          "trip_id",
          "route_id",
          "trip_start_time",
          "trip_start_date",
          "schedule_relationship",
          "current_status",
          "stop_id",
      ]:
        df[col] = df[col].astype("string")

    if df.empty:
      print("No vehicle records to process in target window.")
      return {
          "statusCode": 200,
          "rows_written": 0,
          "t_start": t_start,
          "t_end": t_end,
      }

    stops_df = load_glue_parquet_df("stops")
    dim_feed_versions_df = load_glue_parquet_df("dim_feed_versions")

    grain_cols = ["vehicle_id", "timestamp"]
    grouped_candidates = df.groupby(grain_cols, dropna=True, sort=False)

    # Drop exact duplicates and reset index
    df_dedup_exact = df.drop_duplicates().reset_index(drop=True)

    stop_cols = ["stop_id", "current_stop_sequence", "current_status"]

    # Add row-level and group-level flags
    df_dedup_exact["has_stop_info"] = df_dedup_exact[stop_cols].notna().any(axis=1)
    df_dedup_exact["group_has_stop_info"] = (
        df_dedup_exact.groupby(["vehicle_id", "timestamp"], dropna=True)["has_stop_info"]
        .transform("any")
    )

    # For groups with stop info, keep only rows that have stop info
    # for all-NULL groups, keep the rows so we can retain one clean ping row
    df_filtered = df_dedup_exact[
        df_dedup_exact["has_stop_info"] | (~df_dedup_exact["group_has_stop_info"])
    ].reset_index(drop=True)

    # Collapse all-NULL groups down to a single row per (vehicle_id, timestamp)
    df_all_null_single = (
        df_filtered[~df_filtered["group_has_stop_info"]]
        .drop_duplicates(subset=["vehicle_id", "timestamp"], keep="first")
    )
    df_with_stop_info = df_filtered[df_filtered["group_has_stop_info"]]

    # Union back together and drop temporary helper columns
    df_step2 = (
        pd.concat([df_with_stop_info, df_all_null_single], ignore_index=True)
        .drop(columns=["has_stop_info", "group_has_stop_info"])
        .reset_index(drop=True)
    )

    df_step3 = df_with_stop_info.reset_index(drop=True).copy()

    # Count candidate rows and distinct stop_ids / sequences per (vehicle_id, timestamp)
    grp = df_step3.groupby(grain_cols, dropna=True)

    df_step3["candidate_count"] = grp["stop_id"].transform("size")
    df_step3["distinct_stop_count"] = grp["stop_id"].transform(lambda s: s.nunique(dropna=True))
    df_step3["distinct_seq_count"] = grp["current_stop_sequence"].transform(lambda s: s.nunique(dropna=True))
    df_step3["min_seq"] = grp["current_stop_sequence"].transform("min")
    df_step3["max_seq"] = grp["current_stop_sequence"].transform("max")

    # Check if sequences form an adjacent k -> k+1 boundary handoff
    # (e.g., 2 distinct sequences where max_seq - min_seq == 1)
    is_adjacent_boundary = (
        (df_step3["candidate_count"] > 1)
        & (df_step3["distinct_seq_count"] == 2)
        & ((df_step3["max_seq"] - df_step3["min_seq"]) == 1)
    )

    # Assign a clear classification label per row/group
    has_collision = df_step3["candidate_count"] > 1

    df_step3["collision_type"] = "single_candidate"
    df_step3.loc[has_collision & is_adjacent_boundary, "collision_type"] = "boundary_mapping"
    df_step3.loc[has_collision & (~is_adjacent_boundary), "collision_type"] = "multi_stop_collision"

    df_step4 = df_step3.copy()

    # Normalize ping date/timestamp for matching against dim_feed_versions_df
    ping_ts = pd.to_datetime(df_step4["timestamp"], unit="s", utc=True)
    df_step4["ping_ts"] = ping_ts
    df_step4["_ping_date"] = ping_ts.dt.normalize()  # midnight UTC date if registry uses dates

    # Match each ping to its active feed_version via date/timestamp window
    feeds = dim_feed_versions_df.copy()
    feeds["start_date"] = pd.to_datetime(feeds["feed_start_date"], utc=True).dt.normalize()
    feeds["end_date"] = pd.to_datetime(feeds["feed_end_date"], utc=True).dt.normalize()

    df_step4["_join_key"] = 1
    feeds["_join_key"] = 1

    matched = df_step4.merge(feeds, on="_join_key", how="left")
    in_window = (matched["_ping_date"] >= matched["start_date"]) & (
        matched["end_date"].isna() | (matched["_ping_date"] < matched["end_date"])
    )

    # Keep matched feed_version per original row index; fallback to earliest feed if before first start_date
    df_step4["feed_version"] = np.nan
    df_step4["feed_version"] = df_step4["feed_version"].astype("string")

    valid_matches = matched[in_window]
    df_step4.loc[valid_matches["_orig_idx"] if "_orig_idx" in valid_matches else valid_matches.index, "feed_version"] = (
        valid_matches["feed_version"].values
    )

    # Join stop_lat and stop_lon on (feed_version, stop_id)
    df_step4 = df_step4.merge(
        stops_df[["feed_version", "stop_id", "stop_lat", "stop_lon"]],
        on=["feed_version", "stop_id"],
        how="left",
    ).drop(columns=["_ping_date", "_join_key"])

    df_step4["stop_distance_m"] = haversine_meters(
      df_step4["latitude"],
      df_step4["longitude"],
      df_step4["stop_lat"],
      df_step4["stop_lon"],
  )

    # Smaller distance = higher score (use large penalty if stop coordinates weren't found)
    df_step4["spatial_score"] = np.where(
        df_step4["collision_type"] == "multi_stop_collision",
        -df_step4["stop_distance_m"].fillna(1e9),
        0.0,
    )

    # Boundary score for boundary_mapping: favor higher stop sequence (k -> k+1 forward progression)
    seq_num = pd.to_numeric(df_step4["current_stop_sequence"], errors="coerce")
    df_step4["_seq_num"] = seq_num

    seq_range = (df_step4["max_seq"] - df_step4["min_seq"]).replace(0, np.nan)
    normalized_seq = ((df_step4["_seq_num"] - df_step4["min_seq"]) / seq_range).fillna(0.0)

    df_step4["boundary_score"] = np.where(
        df_step4["collision_type"] == "boundary_mapping",
        normalized_seq,
        0.0,
    )

    # Combine spatial_score (multi_stop_collision) and boundary_score (boundary_mapping)
    df_step4["candidate_score"] = np.select(
        [
            df_step4["collision_type"] == "boundary_mapping",
            df_step4["collision_type"] == "multi_stop_collision",
        ],
        [
            df_step4["boundary_score"],
            df_step4["spatial_score"],
        ],
        default=0.0,
    )

    # Deterministic tie-breakers when candidate_score is equal
    status_priority = (
        df_step4["current_status"]
        .astype("string")
        .str.upper()
        .map({"IN_TRANSIT_TO": 2, "INCOMING_AT": 2, "STOPPED_AT": 1})
        .fillna(0)
    )
    df_step4["_status_priority"] = status_priority
    df_step4["_stop_id_tiebreak"] = df_step4["stop_id"].astype("string").fillna("")

    # Rank candidates within each (vehicle_id, timestamp) and keep the single winning row
    df_resolved_stops = (
        df_step4.sort_values(
            by=["candidate_score", "_status_priority", "_seq_num", "_stop_id_tiebreak"],
            ascending=[False, False, False, True],
            na_position="last",
            kind="mergesort",  # preserves relative order on exact ties
        )
        .drop_duplicates(subset=["vehicle_id", "timestamp"], keep="first")
        .reset_index(drop=True)
    )

    # Drop temporary scoring/classification helper columns before unioning with all-NULL pings
    helper_cols = [
        "candidate_score",
        "boundary_score",
        "spatial_score",
        "stop_distance_m",
        "stop_lat",
        "stop_lon",
        "feed_version",
        "ping_ts",
        "candidate_count",
        "distinct_stop_count",
        "distinct_seq_count",
        "min_seq",
        "max_seq",
        "collision_type",
        "_seq_num",
        "_status_priority",
        "_stop_id_tiebreak",
    ]
    df_resolved_stops = df_resolved_stops.drop(
        columns=[c for c in helper_cols if c in df_resolved_stops.columns]
    )

    # Union back the collapsed all-NULL stop-info pings from Step 2
    df_silver_resolved = pd.concat(
        [df_resolved_stops, df_all_null_single],
        ignore_index=True,
    ).reset_index(drop=True)

    ts_et = pd.to_datetime(
        df_silver_resolved["timestamp"], unit="s", utc=True
    ).dt.tz_convert(TORONTO_TZ)
    df_silver_resolved["timestamp"] = ts_et.dt.as_unit("us")
    df_silver_resolved["silver_date"] = ts_et.dt.strftime("%Y-%m-%d")
    df_silver_resolved["silver_hour"] = ts_et.dt.strftime("%H")

    # Define a strict PyArrow schema for the silver vehicle table
    silver_schema = pa.schema([
        ("entity_id", pa.string()),
        ("vehicle_id", pa.string()),
        ("trip_id", pa.string()),
        ("route_id", pa.string()),
        ("trip_start_time", pa.string()),
        ("trip_start_date", pa.string()),
        ("schedule_relationship", pa.string()),
        ("latitude", pa.float64()),
        ("longitude", pa.float64()),
        ("bearing", pa.float64()),
        ("speed", pa.float64()),
        ("odometer", pa.float64()),
        ("current_stop_sequence", pa.int32()),
        ("current_status", pa.string()),
        ("stop_id", pa.string()),
        ("occupancy_status", pa.string()),
        ("timestamp", pa.timestamp("us", tz="America/Toronto")),
        ("silver_date", pa.string()),
        ("silver_hour", pa.string()),
    ])

    # After creating pandas DataFrame and cleaning values
    table = pa.Table.from_pandas(df_silver_resolved, schema=silver_schema, preserve_index=False)

    silver_root = (
        SILVER_BUCKET_NAME
        if SILVER_BUCKET_NAME.startswith("s3://")
        else f"s3://{SILVER_BUCKET_NAME}"
    )
    pq.write_to_dataset(
        table,
        root_path=f"{silver_root}/vehicles",
        partition_cols=["silver_date", "silver_hour"],
        existing_data_behavior="delete_matching",
        compression="SNAPPY",
    )

    written_partitions = list(
        zip(df_silver_resolved["silver_date"], df_silver_resolved["silver_hour"])
    )
    register_vehicle_partitions(SILVER_BUCKET_NAME, written_partitions)

    return {
    "statusCode": 200,
    "rows_written": int(table.num_rows),
    "t_start": t_start,
    "t_end": t_end,
}

  except Exception as e:
    print(f"ERROR processing EventBridge vehicle event: {str(e)}")
    raise e

# %%
if __name__ == "__main__":
  class MockContext:
    aws_request_id = "local-test"

  mock_event = {"start_epoch": 1795618800, "end_epoch": 1795622400}
  print("running mock...")
  print(process_bronze_vehicles_event(mock_event))

# %%
# # Define local directory for inspection
# local_output_dir = "../../../sandbox/local_silver_output"
# os.makedirs(local_output_dir, exist_ok=True)

# # table = pa.Table.from_pandas(df)
# local_file_path = os.path.join(local_output_dir, "vehicles_silver_cleaned.parquet")

# pq.write_table(table, local_file_path, compression='SNAPPY')
# print(f"\nSaved local Silver Parquet file for inspection at: {os.path.abspath(local_file_path)}")
