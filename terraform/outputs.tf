output "bronze_bucket_id" {
  value       = aws_s3_bucket.bronze_bucket.id
  description = "The name of the S3 Bronze bucket"
}

output "silver_bucket_id" {
  value       = aws_s3_bucket.silver_bucket.id
  description = "The name of the S3 Silver bucket"
}

output "glue_silver_database_name" {
  value       = aws_glue_catalog_database.silver_db.name
  description = "The name of the AWS Glue Catalog database for Silver"
}

output "lambda_function_name" {
  value       = aws_lambda_function.bronze_ingest.function_name
  description = "The name of the deployed Lambda function"
}