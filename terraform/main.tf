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

# Provision Bronze Ingestion Lambda Function
resource "aws_lambda_function" "bronze_ingest" {
  filename      = "../deployment_package.zip" # Points to the zip built by GitHub Actions or local build
  function_name = "ttc-bronze-ingest-lambda"
  role          = var.lambda_role_arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.11"
  timeout       = 30 # Gives the HTTP request plenty of time to fetch the GTFS feed

  # inject the S3 bucket name as an environment variable
  environment {
    variables = {
      BRONZE_BUCKET_NAME = aws_s3_bucket.bronze_bucket.id
    }
  }

  # Tracks code changes via file hash so Lambda updates when code changes
  source_code_hash = filebase64sha256("../deployment_package.zip")
}