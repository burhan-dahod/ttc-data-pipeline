output "bronze_bucket_name" { value = aws_s3_bucket.bronze_bucket.id }
output "silver_bucket_name" { value = aws_s3_bucket.silver_bucket.id }
output "bronze_bucket_arn" { value = aws_s3_bucket.bronze_bucket.arn }
output "silver_bucket_arn" { value = aws_s3_bucket.silver_bucket.arn }