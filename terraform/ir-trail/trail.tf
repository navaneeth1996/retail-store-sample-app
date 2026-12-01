# Multi-region trail: all management events + S3 object data events on the
# monitored (state) bucket. The IR agent builds its Athena table over this bucket.
resource "aws_cloudtrail" "ir" {
  name                          = var.name_prefix
  s3_bucket_name                = aws_s3_bucket.logs.id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true # tamper-evident evidence for IR

  event_selector {
    read_write_type           = "All"
    include_management_events = true

    data_resource {
      type   = "AWS::S3::Object"
      values = ["arn:aws:s3:::${local.monitored_bucket}/"] # all objects in the bucket
    }
  }

  depends_on = [aws_s3_bucket_policy.logs]
}
