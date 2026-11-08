output "bronze_bucket_id" {
  value       = aws_s3_bucket.bronze_bucket.id
  description = "The name of the S3 Bronze bucket"
}

output "lambda_function_name" {
  value       = aws_lambda_function.bronze_ingest.function_name
  description = "The name of the deployed Lambda function"
}