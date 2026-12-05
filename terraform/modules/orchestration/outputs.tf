output "static_gtfs_state_machine_arn" {
  value = aws_sfn_state_machine.static_gtfs_e2e.arn
}

output "silver_vehicles_state_machine_arn" {
  value = aws_sfn_state_machine.silver_vehicles.arn
}

output "eventbridge_start_sfn_role_arn" {
  value = aws_iam_role.eventbridge_start_sfn_role.arn
}