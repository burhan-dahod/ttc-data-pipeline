# Provision Lambda Function
resource "aws_lambda_function" "static_ingest" {
  filename      = "${path.module}/../../../deployment_package_static_gtfs.zip" 
  function_name = "ttc-bronze-static-gtfs-ingest-lambda"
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

# EventBridge Rule: Triggers daily at 6:00 AM UTC
# Format: cron(Minutes Hours Day-of-month Month Day-of-week Year)
resource "aws_cloudwatch_event_rule" "static_schedule" {
  name                = "ttc-bronze-static-gtfs-schedule"
  description         = "Trigger TTC static GTFS ingestion Lambda daily at 6am UTC"
  schedule_expression = "cron(0 6 * * ? *)"
}

# Point the EventBridge rule to the Static GTFS Step Function as a target
resource "aws_cloudwatch_event_target" "invoke_static_lambda_target" {
  rule     = aws_cloudwatch_event_rule.static_schedule.name
  target_id = "static_gtfs_workflow"
  arn      = var.state_machine_arn
  role_arn = var.eventbridge_role_arn
}