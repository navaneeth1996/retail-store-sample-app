output "triage_input_queue_url" { value = aws_sqs_queue.input.url }
output "triage_input_queue_arn" { value = aws_sqs_queue.input.arn }
output "verdicts_topic_arn" { value = aws_sns_topic.verdicts.arn }
output "lambda_name" { value = aws_lambda_function.triage.function_name }
output "cloudtrail_rule" { value = aws_cloudwatch_event_rule.cloudtrail.name }
