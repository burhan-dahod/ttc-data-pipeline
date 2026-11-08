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
  default     = "ttc-data-silver-951928130946-us-east-2-an"
}

variable "glue_silver_database_name" {
  type        = string
  description = "The name of the AWS Glue database for silver tables"
  default     = "ttc_silver_db"
}

variable "lambda_role_arn" {
  type        = string
  description = "The ARN of the IAM execution role you created for the Lambda function"
}