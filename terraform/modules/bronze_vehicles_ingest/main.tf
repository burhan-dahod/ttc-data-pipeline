# Provision Lambda Function
resource "aws_lambda_function" "bronze_ingest" {
  filename      = "${path.module}/../../../deployment_package_bronze_vehicles.zip" 
  function_name = "ttc-bronze-vehicles-ingest-lambda"
  role          = var.lambda_role_arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.11"
  timeout       = 30

  environment {
    variables = {
      BRONZE_BUCKET_NAME = var.bronze_bucket_name
    }
  }

  # Tracks code changes via file hash so Lambda updates when code changes
  source_code_hash = filebase64sha256("${path.module}/../../../deployment_package_bronze_vehicles.zip")
}

# Create an EventBridge rule that triggers every minute
resource "aws_cloudwatch_event_rule" "bronze_schedule" {
  name                = "ttc-bronze-vehicles-ingest-schedule"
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