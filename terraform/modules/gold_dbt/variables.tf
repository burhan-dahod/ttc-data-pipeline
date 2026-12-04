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