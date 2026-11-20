resource "aws_glue_catalog_database" "silver_db" {
  name        = var.glue_silver_database_name
  description = "Glue catalog database for cleaned Silver layer tables"
}

# ECR Repository for the Silver Static GTFS Docker Image
resource "aws_ecr_repository" "silver_static_gtfs_repo" {
  name                 = "ttc-silver-static-gtfs-repo"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

# IAM Role for the Silver Lambda Execution
resource "aws_iam_role" "silver_lambda_role" {
  name = "ttc-silver-static-gtfs-lambda-role"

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

# Attach execution policy for CloudWatch logs
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.silver_lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# IAM Policy for S3 Read (Bronze) and S3 Write (Silver)
resource "aws_iam_role_policy" "silver_s3_access" {
  name = "ttc-silver-s3-access-policy"
  role = aws_iam_role.silver_lambda_role.id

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

# Containerized Lambda Function Resource
resource "aws_lambda_function" "silver_static_gtfs" {
  function_name = "ttc-silver-static-gtfs-lambda"
  role          = aws_iam_role.silver_lambda_role.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.silver_static_gtfs_repo.repository_url}:${var.image_tag}"
  timeout       = 300
  memory_size   = 3008

  environment {
    variables = {
      BRONZE_BUCKET_NAME = var.bronze_bucket_name
      SILVER_BUCKET_NAME = var.silver_bucket_name
    }
  }
}

# Grant S3 Permission to Invoke the Lambda Function
resource "aws_lambda_permission" "allow_s3_bronze_trigger" {
  statement_id  = "AllowExecutionFromS3BronzeBucket"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.silver_static_gtfs.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = var.bronze_bucket_arn
}

resource "aws_iam_role_policy" "silver_glue_partitions" {
  name = "ttc-silver-glue-partitions-policy"
  role = aws_iam_role.silver_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "glue:GetTable",
          "glue:BatchCreatePartition"
        ]
        Resource = [
          "arn:aws:glue:us-east-2:*:catalog",
          "arn:aws:glue:us-east-2:*:database/${aws_glue_catalog_database.silver_db.name}",
          "arn:aws:glue:us-east-2:*:table/${aws_glue_catalog_database.silver_db.name}/*"
        ]
      }
    ]
  })
}