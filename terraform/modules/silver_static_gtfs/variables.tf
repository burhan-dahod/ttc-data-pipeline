variable "glue_silver_database_name" {
  type        = string
  description = "The name of the AWS Glue database for silver tables"
  default     = "ttc_silver_db"
}

variable "bronze_bucket_arn" {
  type        = string
  description = "ARN of the Bronze S3 bucket for S3 access policies"
}

variable "silver_bucket_arn" {
  type        = string
  description = "ARN of the Silver S3 bucket for S3 access policies"
}

variable "silver_bucket_name" {
  type        = string
  description = "Name of the Silver S3 bucket for Lambda environment variables"
}

variable "bronze_bucket_name" { type = string }

variable "image_tag" {
  type        = string
  description = "Docker image tag for the Silver Lambda container"
  default     = "latest"
}