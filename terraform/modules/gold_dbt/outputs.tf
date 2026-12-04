output "lambda_function_name" {
  value       = aws_lambda_function.gold_dbt.function_name
  description = "Name of the deployed Gold dbt Lambda function"
}

output "lambda_function_arn" {
  value       = aws_lambda_function.gold_dbt.arn
  description = "ARN of the deployed Gold dbt Lambda function"
}

output "ecr_repository_url" {
  value       = aws_ecr_repository.gold_dbt_repo.repository_url
  description = "ECR repository URL for the Gold dbt Docker image"
}