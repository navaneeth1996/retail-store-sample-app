# EC2 instance role for the Wazuh box.
#  - SSM Session Manager (no SSH keys, no public access)
#  - least-privilege READ of the findings bucket + queue (for Wazuh's AWS module)

data "aws_iam_policy_document" "wazuh_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "wazuh" {
  name_prefix        = "${var.name_prefix}-"
  assume_role_policy = data.aws_iam_policy_document.wazuh_assume.json
}

# Session Manager access (replaces SSH)
resource "aws_iam_role_policy_attachment" "wazuh_ssm" {
  role       = aws_iam_role.wazuh.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Read only the findings bucket + queue — nothing else
data "aws_iam_policy_document" "wazuh_findings" {
  statement {
    sid       = "ReadFindingsBucket"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.findings.arn, "${aws_s3_bucket.findings.arn}/*"]
  }
  statement {
    sid       = "ConsumeFindingsQueue"
    actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    resources = [aws_sqs_queue.findings.arn]
  }
  # Decrypt GuardDuty findings that were exported SSE-KMS with the gd key.
  statement {
    sid       = "DecryptFindings"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.gd.arn]
  }
  # Ship high-severity alerts to the AI-triage queue (aitriage module, same account).
  statement {
    sid       = "ShipAlertsToTriageQueue"
    actions   = ["sqs:SendMessage"]
    resources = ["arn:aws:sqs:${var.region}:${data.aws_caller_identity.current.account_id}:ai-triage-input"]
  }
}

resource "aws_iam_role_policy" "wazuh_findings" {
  name   = "findings-read"
  role   = aws_iam_role.wazuh.id
  policy = data.aws_iam_policy_document.wazuh_findings.json
}

resource "aws_iam_instance_profile" "wazuh" {
  name_prefix = "${var.name_prefix}-"
  role        = aws_iam_role.wazuh.name
}
