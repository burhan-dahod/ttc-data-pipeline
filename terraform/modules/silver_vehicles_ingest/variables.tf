variable "bronze_bucket_name" {
  type        = string
  description = "Name of the Bronze S3 bucket containing raw vehicle snapshots"
}

variable "bronze_bucket_arn" {
  type        = string
  description = "ARN of the Bronze S3 bucket for read permissions"
}

variable "silver_bucket_name" {
  type        = string
  description = "Name of the Silver S3 bucket for resolved Parquet output"
}

variable "silver_bucket_arn" {
  type        = string
  description = "ARN of the Silver S3 bucket for read/write permissions"
}

variable "glue_silver_database_name" {
  type        = string
  description = "Name of the AWS Glue database for Silver metadata lookups"
  default     = "ttc_silver_db"
}

variable "aws_region" {
  type        = string
  description = "AWS region for ECR, Glue, and S3 clients"
  default     = "us-east-2"
}

variable "image_tag" {
  type        = string
  description = "Docker image tag for the Silver vehicles Lambda container"
  default     = "latest"
}

variable "schedule_expression" {
  type        = string
  description = "EventBridge schedule expression for hourly Silver vehicle processing"
  default     = "cron(5 * * * ? *)"
}

variable "state_machine_arn" {
  type        = string
  description = "ARN of the Vehicles Step Functions state machine triggered on schedule"
}

variable "eventbridge_role_arn" {
  type        = string
  description = "ARN of the IAM role allowing EventBridge to start Step Functions executions"
}