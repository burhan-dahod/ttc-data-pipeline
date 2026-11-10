variable "glue_silver_database_name" {
  type        = string
  description = "The name of the AWS Glue database for silver tables"
  default     = "ttc_silver_db"
}