output "grafana_public_ip" {
  value       = aws_instance.grafana.public_ip
  description = "Public IPv4 address of the Grafana EC2 instance"
}

output "grafana_url" {
  value       = "http://${aws_instance.grafana.public_ip}:3000"
  description = "Public URL for the Grafana web UI"
}

output "grafana_iam_role_arn" {
  value       = aws_iam_role.grafana_ec2_role.arn
  description = "ARN of the IAM role attached to the Grafana EC2 instance"
}