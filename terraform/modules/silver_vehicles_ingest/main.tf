# ECR Repository for the Silver Vehicles Docker Image
resource "aws_ecr_repository" "silver_vehicles_repo" {
  name                 = "ttc-silver-vehicles-repo"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

# IAM Execution Role for Silver Vehicles Lambda
resource "aws_iam_role" "silver_vehicles_lambda_role" {
  name = "ttc-silver-vehicles-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "silver_vehicles_lambda_basic" {
  role       = aws_iam_role.silver_vehicles_lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# S3 Read access to Bronze and Read/Write access to Silver
resource "aws_iam_role_policy" "silver_vehicles_s3_access" {
  name = "ttc-silver-vehicles-s3-access"
  role = aws_iam_role.silver_vehicles_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          var.bronze_bucket_arn,
          "${var.bronze_bucket_arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          var.silver_bucket_arn,
          "${var.silver_bucket_arn}/*"
        ]
      }
    ]
  })
}

# Glue Read access to resolve Silver static GTFS table locations
resource "aws_iam_role_policy" "silver_vehicles_glue_read" {
  name = "ttc-silver-vehicles-glue-read"
  role = aws_iam_role.silver_vehicles_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "glue:GetTable",
          "glue:GetPartitions",
          "glue:BatchCreatePartition",
          "glue:UpdatePartition"
        ]
        Resource = [
          "arn:aws:glue:${var.aws_region}:*:catalog",
          "arn:aws:glue:${var.aws_region}:*:database/${var.glue_silver_database_name}",
          "arn:aws:glue:${var.aws_region}:*:table/${var.glue_silver_database_name}/*"
        ]
      }
    ]
  })
}

# Containerized Silver Vehicles Lambda Function
resource "aws_lambda_function" "silver_vehicles" {
  function_name = "ttc-silver-vehicles-lambda"
  role          = aws_iam_role.silver_vehicles_lambda_role.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.silver_vehicles_repo.repository_url}:${var.image_tag}"
  timeout       = 300
  memory_size   = 3008

  environment {
    variables = {
      BRONZE_BUCKET_NAME = var.bronze_bucket_name
      SILVER_BUCKET_NAME = var.silver_bucket_name
      GLUE_SILVER_DB     = var.glue_silver_database_name
      AWS_REGION_NAME    = var.aws_region
    }
  }
}

# EventBridge Rule: Runs once an hour at minute :05 (UTC)
resource "aws_cloudwatch_event_rule" "silver_vehicles_schedule" {
  name                = "ttc-silver-vehicles-hourly-schedule"
  description         = "Trigger TTC Silver vehicles transform once an hour at :05"
  schedule_expression = var.schedule_expression
}

resource "aws_cloudwatch_event_target" "invoke_silver_vehicles_lambda" {
  rule      = aws_cloudwatch_event_rule.silver_vehicles_schedule.name
  target_id = "silver_vehicles_lambda"
  arn       = aws_lambda_function.silver_vehicles.arn
}

resource "aws_lambda_permission" "allow_eventbridge_to_call_silver_vehicles" {
  statement_id  = "AllowExecutionFromEventBridgeSilverVehicles"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.silver_vehicles.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.silver_vehicles_schedule.arn
}