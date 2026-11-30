data "aws_caller_identity" "current" {}

# Package the lambda/ directory (handler.py, triage_core.py, attack_lookup.json).
data "archive_file" "lambda" {
  type        = "zip"
  source_dir  = "${path.module}/lambda"
  output_path = "${path.module}/build/lambda.zip"
  excludes    = ["__pycache__", "_test_triage.py"]
}
