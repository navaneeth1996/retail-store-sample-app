data "aws_caller_identity" "current" {}

locals {
  logs_bucket = "ir-cloudtrail-logs-${data.aws_caller_identity.current.account_id}"
  trail_arn   = "arn:aws:cloudtrail:${var.region}:${data.aws_caller_identity.current.account_id}:trail/${var.name_prefix}"
}
