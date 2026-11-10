variable "bronze_bucket_name" {
  type        = string
  description = "The name of the S3 bronze bucket passed to the Lambda environment variables"
}

variable "lambda_role_arn" {
  type        = string
  description = "The ARN of the IAM execution role for the static ingestion Lambda function"
}