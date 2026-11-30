# ---- Sink: SNS topic + email subscription (verdicts go here) ----
resource "aws_sns_topic" "verdicts" {
  name = "${var.name_prefix}-verdicts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.verdicts.arn
  protocol  = "email"
  endpoint  = var.alert_email # you must confirm the subscription from your inbox
}

# ---- Source B buffer: SQS the Wazuh integration ships alerts to ----
resource "aws_sqs_queue" "dlq" {
  name                      = "${var.name_prefix}-input-dlq"
  message_retention_seconds = 1209600 # 14 days to inspect failures
}

resource "aws_sqs_queue" "input" {
  name                       = "${var.name_prefix}-input"
  visibility_timeout_seconds = 180 # >= Lambda timeout so a message isn't re-delivered mid-run
  message_retention_seconds  = 86400
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
}
