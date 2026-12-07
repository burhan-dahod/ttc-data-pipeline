variable "aws_region" {
  type        = string
  description = "AWS region for EC2, IAM, Athena, Glue, and S3"
  default     = "us-east-2"
}

variable "gold_bucket_name" {
  type        = string
  description = "Name of the Gold S3 bucket containing Gold data and athena-staging/"
}

variable "gold_bucket_arn" {
  type        = string
  description = "ARN of the Gold S3 bucket"
}

variable "glue_gold_database_name" {
  type        = string
  description = "Glue database name for Gold tables"
  default     = "ttc_gold_db"
}

variable "glue_silver_database_name" {
  type        = string
  description = "Glue database name for Silver tables"
  default     = "ttc_silver_db"
}

variable "allowed_ssh_cidr" {
  type        = string
  description = "CIDR block allowed to SSH to the Grafana EC2 instance (e.g. your IP/32)"
  default     = "0.0.0.0/0"
}