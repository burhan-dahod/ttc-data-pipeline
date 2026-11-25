output "lambda_function_name" {
  value       = aws_lambda_function.silver_vehicles.function_name
  description = "Name of the deployed Silver vehicles Lambda function"
}

output "lambda_function_arn" {
  value       = aws_lambda_function.silver_vehicles.arn
  description = "ARN of the deployed Silver vehicles Lambda function"
}

output "ecr_repository_url" {
  value       = aws_ecr_repository.silver_vehicles_repo.repository_url
  description = "ECR repository URL for the Silver vehicles Docker image"
}