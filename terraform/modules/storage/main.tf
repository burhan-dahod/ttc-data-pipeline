# Bronze S3 Bucket
resource "aws_s3_bucket" "bronze_bucket" {
  bucket = var.bronze_bucket_name
}

resource "aws_s3_bucket_public_access_block" "bronze_block" {
  bucket = aws_s3_bucket.bronze_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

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

# Configure S3 event trigger to invoke the Silver Lambda on new static GTFS uploads
resource "aws_s3_bucket_notification" "bronze_bucket_notification" {
  bucket = aws_s3_bucket.bronze_bucket.id

  lambda_function {
    lambda_function_arn = var.silver_lambda_arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "static-gtfs/"
  }
}

# Gold Layer S3 Bucket for Dimensional Star Schema Parquet Tables
resource "aws_s3_bucket" "gold_bucket" {
  bucket = var.gold_bucket_name

  tags = {
    Environment = "Production"
    Layer       = "Gold"
    Project     = "TTC-Data-Pipeline"
  }
}

resource "aws_s3_bucket_versioning" "gold_versioning" {
  bucket = aws_s3_bucket.gold_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "gold_block" {
  bucket = aws_s3_bucket.gold_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Auto-delete temporary dbt/Athena query staging files after 7 days
resource "aws_s3_bucket_lifecycle_configuration" "gold_staging_cleanup" {
  bucket = aws_s3_bucket.gold_bucket.id

  rule {
    id     = "expire-athena-dbt-staging"
    status = "Enabled"

    filter {
      prefix = "athena-staging/"
    }

    expiration {
      days = 7
    }
  }
}