data "aws_caller_identity" "current" {}

# Findings bucket: GuardDuty (Stage 10) and CloudTrail export here; Wazuh's AWS
# module reads new objects (via the SQS notification below).
resource "aws_s3_bucket" "findings" {
  bucket        = "${var.name_prefix}-findings-${data.aws_caller_identity.current.account_id}"
  force_destroy = true # lab: allow destroy even with objects
}

resource "aws_s3_bucket_public_access_block" "findings" {
  bucket                  = aws_s3_bucket.findings.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "findings" {
  bucket = aws_s3_bucket.findings.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Queue Wazuh polls; S3 notifies it on new findings objects.
resource "aws_sqs_queue" "findings" {
  name                      = "${var.name_prefix}-findings"
  message_retention_seconds = 86400
}

# Allow the findings bucket to publish notifications to the queue.
data "aws_iam_policy_document" "findings_queue" {
  statement {
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.findings.arn]
    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }
    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.findings.arn]
    }
  }
}

resource "aws_sqs_queue_policy" "findings" {
  queue_url = aws_sqs_queue.findings.id
  policy    = data.aws_iam_policy_document.findings_queue.json
}

resource "aws_s3_bucket_notification" "findings" {
  bucket = aws_s3_bucket.findings.id
  queue {
    queue_arn = aws_sqs_queue.findings.arn
    events    = ["s3:ObjectCreated:*"]
  }
  depends_on = [aws_sqs_queue_policy.findings]
}
