# Provision Lambda Function
resource "aws_lambda_function" "static_ingest" {
  filename      = "${path.module}/../../../deployment_package_static_gtfs.zip" 
  function_name = "ttc-static-gtfs-ingest-lambda"
  role          = var.lambda_role_arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.11"
  timeout       = 60
  memory_size   = 1024

  environment {
    variables = {
      BRONZE_BUCKET_NAME = var.bronze_bucket_name
    }
  }

  source_code_hash = filebase64sha256("${path.module}/../../../deployment_package_static_gtfs.zip")
}

# EventBridge Rule: Triggers at 00:00 UTC on the 1st day of every month
# Format: cron(Minutes Hours Day-of-month Month Day-of-week Year)
resource "aws_cloudwatch_event_rule" "static_schedule" {
  name                = "ttc-static-gtfs-monthly-schedule"
  description         = "Trigger TTC static GTFS ingestion Lambda on the first of every month"
  schedule_expression = "cron(0 0 1 * ? *)"
}

# Point the EventBridge rule to the Lambda function as a target
resource "aws_cloudwatch_event_target" "invoke_static_lambda_target" {
  rule      = aws_cloudwatch_event_rule.static_schedule.name
  target_id = "static_ingest_lambda"
  arn       = aws_lambda_function.static_ingest.arn
}

# Grant EventBridge permission to invoke the static Lambda function
resource "aws_lambda_permission" "allow_eventbridge_to_call_static_lambda" {
  statement_id  = "AllowExecutionFromEventBridgeStatic"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.static_ingest.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.static_schedule.arn
}