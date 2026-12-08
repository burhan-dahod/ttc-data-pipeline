variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "us-east-2"
}

variable "bronze_bucket_name" {
  type        = string
  description = "The S3 bucket name for raw ttc data"
}

variable "silver_bucket_name" {
  type        = string
  description = "The S3 bucket name for silver layer data"
}

variable "glue_silver_database_name" {
  type        = string
  description = "The name of the AWS Glue database for silver tables"
  default     = "ttc_silver_db"
}

variable "lambda_role_arn" {
  type        = string
  description = "The ARN of the IAM execution role created for the Lambda function"
}

variable "image_tag" {
  type        = string
  description = "Docker image tag passed from GitHub Actions CI/CD"
  default     = "latest"
}

variable "gold_bucket_name" {
  type        = string
  description = "The S3 bucket name for gold layer data"
}

variable "glue_gold_database_name" {
  type        = string
  description = "The name of the AWS Glue database for gold tables"
  default     = "ttc_gold_db"
}

variable "silver_static_image_tag" {
  type        = string
  description = "Docker image tag for the Silver Static GTFS Lambda container"
  default     = "latest"
}

variable "silver_vehicles_image_tag" {
  type        = string
  description = "Docker image tag for the Silver Vehicles Lambda container"
  default     = "latest"
}

variable "gold_image_tag" {
  type        = string
  description = "Docker image tag for the Gold dbt Lambda container"
  default     = "latest"
}

variable "allowed_ssh_cidr" {
  type        = string
  description = "CIDR block allowed to SSH to the Grafana EC2 instance (e.g. your IP/32)"
  default     = "0.0.0.0/0"
}