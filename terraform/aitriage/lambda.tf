resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name_prefix}"
  retention_in_days = 14
}

resource "aws_lambda_function" "triage" {
  function_name    = var.name_prefix
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 120 # Bedrock Converse can take tens of seconds
  memory_size      = 256

  environment {
    variables = {
      SNS_TOPIC_ARN   = aws_sns_topic.verdicts.arn
      MODEL_ID        = var.model_id
      MIN_WAZUH_LEVEL = tostring(var.min_wazuh_level)
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda]
}
