# ---- Source B: SQS -> Lambda ----
# No ESM filter: Wazuh (<level>10) and the integration script already gate at
# level 10 before anything reaches this queue, and the handler re-checks
# (MIN_WAZUH_LEVEL). A jsonencode-based numeric filter also escapes ">" to
# ">", which is fragile; we rely on the three other gates instead.
resource "aws_lambda_event_source_mapping" "wazuh" {
  event_source_arn = aws_sqs_queue.input.arn
  function_name    = aws_lambda_function.triage.arn
  batch_size       = 5
}

# ---- Source A: CloudTrail risky actions -> EventBridge -> Lambda ----
resource "aws_cloudwatch_event_rule" "cloudtrail" {
  name        = "${var.name_prefix}-cloudtrail-risky"
  description = "Risky CloudTrail management actions for AI triage"
  event_pattern = jsonencode({
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail        = { eventName = var.cloudtrail_event_names }
  })
}

resource "aws_cloudwatch_event_target" "lambda" {
  rule      = aws_cloudwatch_event_rule.cloudtrail.name
  target_id = "triage-lambda"
  arn       = aws_lambda_function.triage.arn
}

resource "aws_lambda_permission" "events" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.triage.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.cloudtrail.arn
}
