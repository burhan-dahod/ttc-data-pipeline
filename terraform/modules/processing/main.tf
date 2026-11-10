resource "aws_glue_catalog_database" "silver_db" {
  name        = var.glue_silver_database_name
  description = "Glue catalog database for cleaned Silver layer tables"
}