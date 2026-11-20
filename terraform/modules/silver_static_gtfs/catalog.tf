locals {
  silver_tables = {
    stops = {
      description = "Cleaned GTFS stops partitioned by feed_version"
      s3_prefix   = "stops"
      partition_keys = [
        {
          name = "feed_version"
          type = "string"
        }
      ]
      columns = [
        { name = "stop_id", type = "string" },
        { name = "stop_code", type = "string" },
        { name = "stop_name", type = "string" },
        { name = "stop_desc", type = "string" },
        { name = "stop_lat", type = "double" },
        { name = "stop_lon", type = "double" },
        { name = "zone_id", type = "string" },
        { name = "stop_url", type = "string" },
        { name = "location_type", type = "bigint" },
        { name = "parent_station", type = "string" },
        { name = "stop_timezone", type = "string" },
        { name = "wheelchair_boarding", type = "bigint" }
      ]
    }

    stop_times = {
      description = "Cleaned GTFS stop_times partitioned by feed_version"
      s3_prefix   = "stop_times"
      partition_keys = [
        {
          name = "feed_version"
          type = "string"
        }
      ]
      columns = [
        { name = "trip_id", type = "string" },
        { name = "arrival_time", type = "string" },
        { name = "departure_time", type = "string" },
        { name = "stop_id", type = "string" },
        { name = "stop_sequence", type = "bigint" },
        { name = "stop_headsign", type = "string" },
        { name = "pickup_type", type = "bigint" },
        { name = "drop_off_type", type = "bigint" },
        { name = "shape_dist_traveled", type = "double" },
        { name = "timepoint", type = "bigint" }
      ]
    }

    trips = {
      description = "Cleaned GTFS trips partitioned by feed_version"
      s3_prefix   = "trips"
      partition_keys = [
        {
          name = "feed_version"
          type = "string"
        }
      ]
      columns = [
        { name = "trip_id", type = "string" },
        { name = "route_id", type = "string" },
        { name = "service_id", type = "string" },
        { name = "trip_headsign", type = "string" },
        { name = "trip_short_name", type = "string" },
        { name = "direction_id", type = "bigint" },
        { name = "block_id", type = "string" },
        { name = "shape_id", type = "string" },
        { name = "wheelchair_accessible", type = "bigint" },
        { name = "bikes_allowed", type = "bigint" }
      ]
    }

    routes = {
      description = "Cleaned GTFS routes partitioned by feed_version"
      s3_prefix   = "routes"
      partition_keys = [
        {
          name = "feed_version"
          type = "string"
        }
      ]
      columns = [
        { name = "route_id", type = "string" },
        { name = "agency_id", type = "string" },
        { name = "route_short_name", type = "string" },
        { name = "route_long_name", type = "string" },
        { name = "route_desc", type = "string" },
        { name = "route_type", type = "bigint" },
        { name = "route_url", type = "string" },
        { name = "route_color", type = "string" },
        { name = "route_text_color", type = "string" }
      ]
    }

    calendar = {
      description = "Cleaned GTFS calendar service schedules partitioned by feed_version"
      s3_prefix   = "calendar"
      partition_keys = [
        {
          name = "feed_version"
          type = "string"
        }
      ]
      columns = [
        { name = "service_id", type = "string" },
        { name = "monday", type = "bigint" },
        { name = "tuesday", type = "bigint" },
        { name = "wednesday", type = "bigint" },
        { name = "thursday", type = "bigint" },
        { name = "friday", type = "bigint" },
        { name = "saturday", type = "bigint" },
        { name = "sunday", type = "bigint" },
        { name = "start_date", type = "timestamp" },
        { name = "end_date", type = "timestamp" }
      ]
    }

    dim_feed_versions = {
      description    = "Consolidated lookup registry of processed GTFS feed versions and effective dates"
      s3_prefix      = "dim_feed_versions"
      partition_keys = []
      columns = [
        { name = "feed_version", type = "string" },
        { name = "feed_start_date", type = "timestamp" },
        { name = "feed_end_date", type = "timestamp" },
        { name = "processed_timestamp", type = "timestamp" }
      ]
    }
  }
}

resource "aws_glue_catalog_table" "silver_tables" {
  for_each = local.silver_tables

  name          = each.key
  database_name = aws_glue_catalog_database.silver_db.name
  table_type    = "EXTERNAL_TABLE"
  description   = each.value.description

  parameters = {
    classification              = "parquet"
    "parquet.compression"       = "SNAPPY"
    "EXTERNAL"                  = "TRUE"
  }

  dynamic "partition_keys" {
    for_each = each.value.partition_keys
    content {
      name = partition_keys.value.name
      type = partition_keys.value.type
    }
  }

  storage_descriptor {
    location      = "s3://${var.silver_bucket_name}/${each.value.s3_prefix}/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      name                  = "ParquetHiveSerDe"
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
      parameters = {
        "serialization.format" = "1"
      }
    }

    dynamic "columns" {
      for_each = each.value.columns
      content {
        name = columns.value.name
        type = columns.value.type
      }
    }
  }
}