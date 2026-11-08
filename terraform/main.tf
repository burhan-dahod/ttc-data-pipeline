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
  filename      = "../deployment_package.zip" # Points to the zip built by GitHub Actions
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

# Create an EventBridge rule that triggers every minute
resource "aws_cloudwatch_event_rule" "bronze_schedule" {
  name                = "ttc-bronze-ingest-schedule"
  description         = "Trigger TTC bronze ingestion Lambda periodically"
  schedule_expression = "rate(1 minute)"
}

# Point the rule to Lambda function as a target
resource "aws_cloudwatch_event_target" "invoke_lambda_target" {
  rule      = aws_cloudwatch_event_rule.bronze_schedule.name
  target_id = "bronze_ingest_lambda"
  arn       = aws_lambda_function.bronze_ingest.arn
}

# Grant Amazon EventBridge permission to invoke lambda function
resource "aws_lambda_permission" "allow_eventbridge_to_call_lambda" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.bronze_ingest.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.bronze_schedule.arn
}