locals {
  silver_vehicle_tables = {
    vehicles = {
      description = "Cleaned and deduplicated TTC vehicle telemetry partitioned by silver_date and silver_hour (America/Toronto)"
      s3_prefix   = "vehicles"
      partition_keys = [
        {
          name = "silver_date"
          type = "string"
        },
        {
          name = "silver_hour"
          type = "string"
        }
      ]
      columns = [
        { name = "entity_id", type = "string" },
        { name = "vehicle_id", type = "string" },
        { name = "trip_id", type = "string" },
        { name = "route_id", type = "string" },
        { name = "trip_start_time", type = "string" },
        { name = "trip_start_date", type = "string" },
        { name = "schedule_relationship", type = "string" },
        { name = "latitude", type = "double" },
        { name = "longitude", type = "double" },
        { name = "bearing", type = "double" },
        { name = "speed", type = "double" },
        { name = "odometer", type = "double" },
        { name = "current_stop_sequence", type = "int" },
        { name = "current_status", type = "string" },
        { name = "stop_id", type = "string" },
        { name = "occupancy_status", type = "string" },
        { name = "timestamp", type = "timestamp" }
      ]
    }
  }
}

resource "aws_glue_catalog_table" "silver_vehicle_tables" {
  for_each = local.silver_vehicle_tables

  name          = each.key
  database_name = var.glue_silver_database_name
  table_type    = "EXTERNAL_TABLE"
  description   = each.value.description

  parameters = {
    classification        = "parquet"
    "parquet.compression" = "SNAPPY"
    "EXTERNAL"            = "TRUE"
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