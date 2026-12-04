variable "silver_bucket_arn" {
  type        = string
  description = "ARN of the Silver S3 bucket for read permissions"
}

variable "gold_bucket_name" {
  type        = string
  description = "Name of the Gold S3 bucket for Iceberg warehouse and Athena staging"
}

variable "gold_bucket_arn" {
  type        = string
  description = "ARN of the Gold S3 bucket for read/write permissions"
}

variable "glue_silver_database_name" {
  type        = string
  description = "Name of the AWS Glue database for Silver tables"
  default     = "ttc_silver_db"
}

variable "glue_gold_database_name" {
  type        = string
  description = "Name of the AWS Glue database for Gold tables"
  default     = "ttc_gold_db"
}

variable "aws_region" {
  type        = string
  description = "AWS region for ECR, Athena, Glue, and S3"
  default     = "us-east-2"
}

variable "image_tag" {
  type        = string
  description = "Docker image tag for the Gold dbt Lambda container"
  default     = "latest"
}

variable "schedule_expression" {
  type        = string
  description = "EventBridge schedule expression for Gold dbt runs"
  default     = "cron(15 * * * ? *)"
}

variable "enable_schedule" {
  type        = bool
  description = "Whether to create an EventBridge schedule rule for the Gold dbt Lambda"
  default     = false
}