output "trail_name" { value = aws_cloudtrail.ir.name }
output "trail_arn" { value = aws_cloudtrail.ir.arn }
output "logs_bucket" { value = aws_s3_bucket.logs.id }
# Athena table LOCATION for the IR agent's setup node:
output "cloudtrail_s3_prefix" {
  value = "s3://${aws_s3_bucket.logs.id}/AWSLogs/${data.aws_caller_identity.current.account_id}/CloudTrail/"
}
