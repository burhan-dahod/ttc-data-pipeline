output "lambda_function_name" {
  value       = aws_lambda_function.bronze_ingest.function_name
  description = "The name of the deployed bronze ingestion Lambda function"
}

output "lambda_function_arn" {
  value       = aws_lambda_function.bronze_ingest.arn
  description = "The ARN of the deployed bronze ingestion Lambda function"
}