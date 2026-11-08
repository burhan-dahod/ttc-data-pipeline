# Silver Layer S3 Bucket for Cleaned Parquet/Delta Files
resource "aws_s3_bucket" "silver_bucket" {
  bucket = var.silver_bucket_name

  tags = {
    Environment = "Production"
    Layer       = "Silver"
    Project     = "TTC-Data-Pipeline"
  }
}

# Enable S3 Versioning for ACID transaction safety
resource "aws_s3_bucket_versioning" "silver_versioning" {
  bucket = aws_s3_bucket.silver_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "silver_block" {
  bucket = aws_s3_bucket.silver_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# AWS Glue Catalog Database for Silver Tables & Athena Querying
resource "aws_glue_catalog_database" "silver_db" {
  name        = var.glue_silver_database_name
  description = "Glue catalog database for cleaned Silver layer tables"
}