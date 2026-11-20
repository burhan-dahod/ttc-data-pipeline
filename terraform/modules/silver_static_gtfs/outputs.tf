output "glue_silver_database_name" {
  value       = aws_glue_catalog_database.silver_db.name
  description = "The name of the AWS Glue Catalog database for Silver"
}

output "glue_silver_database_arn" {
  value       = aws_glue_catalog_database.silver_db.arn
  description = "The ARN of the AWS Glue Catalog database for Silver"
}

output "silver_lambda_arn" {
  value       = aws_lambda_function.silver_static_gtfs.arn
  description = "ARN of the containerized Silver static GTFS Lambda function"
}

output "silver_catalog_table_names" {
  value       = { for k, t in aws_glue_catalog_table.silver_tables : k => t.name }
  description = "Map of Glue catalog table names created in the Silver database"
}