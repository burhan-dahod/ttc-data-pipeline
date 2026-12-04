output "codebuild_project_name" {
  value       = aws_codebuild_project.gold_dbt.name
  description = "Name of the deployed Gold dbt CodeBuild project"
}

output "codebuild_project_arn" {
  value       = aws_codebuild_project.gold_dbt.arn
  description = "ARN of the deployed Gold dbt CodeBuild project"
}

output "github_connection_arn" {
  value       = aws_codestarconnections_connection.github.arn
  description = "ARN of the AWS CodeConnections GitHub connection (approve once in AWS Console)"
}