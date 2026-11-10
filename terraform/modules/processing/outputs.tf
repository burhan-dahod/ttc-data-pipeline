output "glue_silver_database_name" {
  value       = aws_glue_catalog_database.silver_db.name
  description = "The name of the AWS Glue Catalog database for Silver"
}

output "glue_silver_database_arn" {
  value       = aws_glue_catalog_database.silver_db.arn
  description = "The ARN of the AWS Glue Catalog database for Silver"
}