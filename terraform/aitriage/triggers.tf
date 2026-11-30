# ---- Source B: SQS -> Lambda (with a level>=N body filter, defense-in-depth) ----
resource "aws_lambda_event_source_mapping" "wazuh" {
  event_source_arn = aws_sqs_queue.input.arn
  function_name    = aws_lambda_function.triage.arn
  batch_size       = 5

  filter_criteria {
    filter {
      pattern = jsonencode({
        body = { rule = { level = [{ numeric = [">=", var.min_wazuh_level] }] } }
      })
    }
  }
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
