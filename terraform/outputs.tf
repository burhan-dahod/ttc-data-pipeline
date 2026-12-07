# terraform/outputs.tf

output "bronze_bucket_id" {
  value       = module.storage.bronze_bucket_name
  description = "The name of the S3 Bronze bucket"
}

output "silver_bucket_id" {
  value       = module.storage.silver_bucket_name
  description = "The name of the S3 Silver bucket"
}

output "gold_bucket_id" {
  value       = module.storage.gold_bucket_name
  description = "The name of the S3 Gold bucket"
}

output "glue_silver_database_name" {
  value       = module.silver_static_gtfs.glue_silver_database_name
  description = "The name of the AWS Glue Catalog database for Silver"
}

output "vehicles_lambda_function_name" {
  value       = module.bronze_vehicles_ingest.lambda_function_name
  description = "The name of the deployed vehicles ingestion Lambda function"
}

output "static_lambda_function_name" {
  value       = module.bronze_static_gtfs_ingest.lambda_function_name
  description = "The name of the deployed static GTFS ingestion Lambda function"
}

output "silver_vehicles_lambda_function_name" {
  value       = module.silver_vehicles_ingest.lambda_function_name
  description = "The name of the deployed Silver vehicles Lambda function"
}

output "gold_lambda_function_name" {
  value       = module.gold_dbt.lambda_function_name
  description = "The name of the deployed Gold dbt Lambda function"
}

output "gold_lambda_function_arn" {
  value       = module.gold_dbt.lambda_function_arn
  description = "The ARN of the deployed Gold dbt Lambda function"
}

output "gold_ecr_repository_url" {
  value       = module.gold_dbt.ecr_repository_url
  description = "ECR repository URL for the Gold dbt Docker image"
}

output "grafana_public_ip" {
  value       = module.grafana_ec2.grafana_public_ip
  description = "Public IPv4 address of the Grafana EC2 instance"
}

output "grafana_url" {
  value       = module.grafana_ec2.grafana_url
  description = "Public URL for the Grafana web UI"
}