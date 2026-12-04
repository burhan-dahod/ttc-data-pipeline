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

output "gold_codebuild_project_name" {
  value       = module.gold_dbt.codebuild_project_name
  description = "The name of the deployed Gold dbt CodeBuild project"
}

output "gold_codebuild_project_arn" {
  value       = module.gold_dbt.codebuild_project_arn
  description = "The ARN of the deployed Gold dbt CodeBuild project"
}

output "gold_github_connection_arn" {
  value       = module.gold_dbt.github_connection_arn
  description = "ARN of the GitHub CodeConnection (complete handshake in AWS Console if Pending)"
}