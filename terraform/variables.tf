variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "us-east-2"
}

variable "bronze_bucket_name" {
  type        = string
  description = "The S3 bucket name for raw ttc data"
}

variable "lambda_role_arn" {
  type        = string
  description = "The ARN of the IAM execution role you created for the Lambda function"
}