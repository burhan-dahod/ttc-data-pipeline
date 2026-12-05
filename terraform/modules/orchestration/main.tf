# Execution Role for Static GTFS Step Function
resource "aws_iam_role" "static_gtfs_sfn_role" {
  name = "ttc-static-gtfs-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "static_gtfs_sfn_lambda_invoke" {
  name = "ttc-static-gtfs-sfn-lambda-invoke"
  role = aws_iam_role.static_gtfs_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "lambda:InvokeFunction"
      Resource = [
        var.bronze_static_lambda_arn,
        "${var.bronze_static_lambda_arn}:*",
        var.silver_static_lambda_arn,
        "${var.silver_static_lambda_arn}:*",
        var.gold_dbt_lambda_arn,
        "${var.gold_dbt_lambda_arn}:*"
      ]
    }]
  })
}

# Execution Role for Silver Vehicles Step Function
resource "aws_iam_role" "silver_vehicles_sfn_role" {
  name = "ttc-silver-vehicles-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "silver_vehicles_sfn_lambda_invoke" {
  name = "ttc-silver-vehicles-sfn-lambda-invoke"
  role = aws_iam_role.silver_vehicles_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "lambda:InvokeFunction"
      Resource = [
        var.silver_vehicles_lambda_arn,
        "${var.silver_vehicles_lambda_arn}:*",
        var.gold_dbt_lambda_arn,
        "${var.gold_dbt_lambda_arn}:*"
      ]
    }]
  })
}

# Step Functions State Machines
resource "aws_sfn_state_machine" "static_gtfs_e2e" {
  name     = "ttc-static-gtfs-workflow"
  role_arn = aws_iam_role.static_gtfs_sfn_role.arn
  type     = "STANDARD"

  definition = file("${path.module}/definitions/static_gtfs.asl.json")
}

resource "aws_sfn_state_machine" "silver_vehicles" {
  name     = "ttc-vehicles-workflow"
  role_arn = aws_iam_role.silver_vehicles_sfn_role.arn
  type     = "STANDARD"

  definition = file("${path.module}/definitions/vehicles.asl.json")
}

# EventBridge Role to Start Step Functions Executions
resource "aws_iam_role" "eventbridge_start_sfn_role" {
  name = "ttc-eventbridge-start-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "eventbridge_start_sfn_policy" {
  name = "ttc-eventbridge-start-sfn-policy"
  role = aws_iam_role.eventbridge_start_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "states:StartExecution"
      Resource = [
        aws_sfn_state_machine.static_gtfs_e2e.arn,
        aws_sfn_state_machine.silver_vehicles.arn
      ]
    }]
  })
}