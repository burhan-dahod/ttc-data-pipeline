# ECR Repository for the Gold dbt Docker Image
resource "aws_ecr_repository" "gold_dbt_repo" {
  name                 = "ttc-gold-dbt-repo"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

# IAM Execution Role for Gold dbt Lambda
resource "aws_iam_role" "gold_dbt_lambda_role" {
  name = "ttc-gold-dbt-lambda-role"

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

resource "aws_iam_role_policy_attachment" "gold_dbt_lambda_basic" {
  role       = aws_iam_role.gold_dbt_lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# S3 Read access to Silver and Read/Write access to Gold (Iceberg warehouse + Athena staging)
resource "aws_iam_role_policy" "gold_dbt_s3_access" {
  name = "ttc-gold-dbt-s3-access"
  role = aws_iam_role.gold_dbt_lambda_role.id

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
          var.silver_bucket_arn,
          "${var.silver_bucket_arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]
        Resource = [
          var.gold_bucket_arn,
          "${var.gold_bucket_arn}/*"
        ]
      }
    ]
  })
}

# Athena query execution permissions for dbt-athena
resource "aws_iam_role_policy" "gold_dbt_athena_access" {
  name = "ttc-gold-dbt-athena-access"
  role = aws_iam_role.gold_dbt_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:StopQueryExecution",
          "athena:GetWorkGroup"
        ]
        Resource = "*"
      }
    ]
  })
}

# Glue Catalog access for reading Silver and creating/updating Gold views and Iceberg tables
resource "aws_iam_role_policy" "gold_dbt_glue_access" {
  name = "ttc-gold-dbt-glue-access"
  role = aws_iam_role.gold_dbt_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetTableVersion",
          "glue:GetTableVersions",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:BatchGetPartition"
        ]
        Resource = [
          "arn:aws:glue:${var.aws_region}:*:catalog",
          "arn:aws:glue:${var.aws_region}:*:database/${var.glue_silver_database_name}",
          "arn:aws:glue:${var.aws_region}:*:table/${var.glue_silver_database_name}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:CreateDatabase",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetTableVersion",
          "glue:GetTableVersions",
          "glue:CreateTable",
          "glue:UpdateTable",
          "glue:DeleteTable",
          "glue:DeleteTableVersion",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:BatchGetPartition",
          "glue:BatchCreatePartition",
          "glue:BatchDeletePartition",
          "glue:UpdatePartition"
        ]
        Resource = [
          "arn:aws:glue:${var.aws_region}:*:catalog",
          "arn:aws:glue:${var.aws_region}:*:database/${var.glue_gold_database_name}",
          "arn:aws:glue:${var.aws_region}:*:table/${var.glue_gold_database_name}/*"
        ]
      }
    ]
  })
}

# Containerized Gold dbt Lambda Function
resource "aws_lambda_function" "gold_dbt" {
  function_name = "ttc-gold-dbt-lambda"
  role          = aws_iam_role.gold_dbt_lambda_role.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.gold_dbt_repo.repository_url}:${var.image_tag}"
  timeout       = 300
  memory_size   = 1024

  environment {
    variables = {
      DBT_PROJECT_DIR  = "/var/task/dbt_project"
      DBT_PROFILES_DIR = "/var/task/dbt_project"
      DBT_TARGET       = "prod"
      GOLD_BUCKET_NAME = var.gold_bucket_name
      AWS_REGION_NAME  = var.aws_region
    }
  }
}

# Optional EventBridge Rule
resource "aws_cloudwatch_event_rule" "gold_dbt_schedule" {
  count               = var.enable_schedule ? 1 : 0
  name                = "ttc-gold-dbt-schedule"
  description         = "Trigger TTC Gold dbt Lambda on schedule"
  schedule_expression = var.schedule_expression
}

resource "aws_cloudwatch_event_target" "invoke_gold_dbt_lambda" {
  count     = var.enable_schedule ? 1 : 0
  rule      = aws_cloudwatch_event_rule.gold_dbt_schedule[0].name
  target_id = "gold_dbt_lambda"
  arn       = aws_lambda_function.gold_dbt.arn
}

resource "aws_lambda_permission" "allow_eventbridge_to_call_gold_dbt" {
  count         = var.enable_schedule ? 1 : 0
  statement_id  = "AllowExecutionFromEventBridgeGoldDbt"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.gold_dbt.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.gold_dbt_schedule[0].arn
}