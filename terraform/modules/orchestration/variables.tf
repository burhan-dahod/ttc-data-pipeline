variable "aws_region" {
  type        = string
  description = "AWS region for Step Functions and IAM resources"
  default     = "us-east-2"
}

variable "bronze_static_lambda_arn" {
  type        = string
  description = "ARN of the Bronze static GTFS ingest Lambda"
}

variable "silver_static_lambda_arn" {
  type        = string
  description = "ARN of the Silver static GTFS Lambda"
}

variable "silver_vehicles_lambda_arn" {
  type        = string
  description = "ARN of the Silver vehicles Lambda"
}

variable "gold_dbt_lambda_arn" {
  type        = string
  description = "ARN of the Gold dbt Lambda"
}