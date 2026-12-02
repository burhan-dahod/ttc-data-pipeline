output "bronze_bucket_name" { value = aws_s3_bucket.bronze_bucket.id }
output "silver_bucket_name" { value = aws_s3_bucket.silver_bucket.id }
output "bronze_bucket_arn" { value = aws_s3_bucket.bronze_bucket.arn }
output "silver_bucket_arn" { value = aws_s3_bucket.silver_bucket.arn }
output "gold_bucket_name" { value = aws_s3_bucket.gold_bucket.id }
output "gold_bucket_arn"  { value = aws_s3_bucket.gold_bucket.arn }

output "bronze_notification_id" {
  value       = aws_s3_bucket_notification.bronze_bucket_notification.id
  description = "ID of the S3 bucket notification wiring Bronze to the Silver Lambda"
}