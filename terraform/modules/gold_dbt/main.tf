# AWS CodeConnections link to GitHub (requires 1-click approval in AWS Console after initial apply)
resource "aws_codestarconnections_connection" "github" {
  name          = "ttc-pipeline-github"
  provider_type = "GitHub"
}

# IAM Service Role for Gold dbt CodeBuild Project
resource "aws_iam_role" "gold_dbt_codebuild_role" {
  name = "ttc-gold-dbt-codebuild-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "codebuild.amazonaws.com"
      }
    }]
  })
}

# CloudWatch Logs & CodeConnections permissions for CodeBuild
resource "aws_iam_role_policy" "gold_dbt_codebuild_base" {
  name = "ttc-gold-dbt-codebuild-base"
  role = aws_iam_role.gold_dbt_codebuild_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "codestar-connections:UseConnection",
          "codeconnections:UseConnection"
        ]
        Resource = aws_codestarconnections_connection.github.arn
      }
    ]
  })
}

# S3 Read access to Silver and Read/Write access to Gold (Iceberg warehouse + Athena staging)
resource "aws_iam_role_policy" "gold_dbt_s3_access" {
  name = "ttc-gold-dbt-s3-access"
  role = aws_iam_role.gold_dbt_codebuild_role.id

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
  role = aws_iam_role.gold_dbt_codebuild_role.id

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
  role = aws_iam_role.gold_dbt_codebuild_role.id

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
          "glue:CreateTable",
          "glue:UpdateTable",
          "glue:DeleteTable",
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

# AWS CodeBuild Project to Execute dbt-athena
resource "aws_codebuild_project" "gold_dbt" {
  name          = "ttc-gold-dbt-runner"
  description   = "Runs dbt-athena transformations and tests for the TTC Gold star schema"
  service_role  = aws_iam_role.gold_dbt_codebuild_role.arn
  build_timeout = 30

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/standard:7.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "DBT_PROFILES_DIR"
      value = "."
    }

    environment_variable {
      name  = "DBT_TARGET"
      value = "prod"
    }

    environment_variable {
      name  = "DBT_ARGS"
      value = ""
    }

    environment_variable {
      name  = "GOLD_BUCKET_NAME"
      value = var.gold_bucket_name
    }

    environment_variable {
      name  = "AWS_REGION_NAME"
      value = var.aws_region
    }
  }

  source {
    type            = "GITHUB"
    location        = var.github_repo_url
    git_clone_depth = 1
    buildspec       = var.buildspec_path

    auth {
      type     = "CODECONNECTIONS"
      resource = aws_codestarconnections_connection.github.arn
    }
  }

  source_version = var.github_branch
}