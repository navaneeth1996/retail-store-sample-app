# --- Stage 10: GuardDuty findings -> S3 (native export, KMS-encrypted) -> Wazuh ---
# The detector itself is enabled outside Terraform (`aws guardduty create-detector`);
# its id comes in via var.guardduty_detector_id. Terraform owns the export plumbing:
# the KMS key GuardDuty encrypts exports with, the bucket policy that lets GuardDuty
# write, and the publishing destination that binds them to the detector.

# KMS key GuardDuty uses to encrypt findings written to the findings bucket.
resource "aws_kms_key" "gd" {
  description             = "GuardDuty findings export encryption"
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.gd_kms.json
}

resource "aws_kms_alias" "gd" {
  name          = "alias/${var.name_prefix}-guardduty"
  target_key_id = aws_kms_key.gd.key_id
}

data "aws_iam_policy_document" "gd_kms" {
  # Account admins retain full control of the key.
  statement {
    sid       = "AllowAccountAdmin"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
  # GuardDuty may use the key only to encrypt the findings it exports (confused-deputy
  # guarded by aws:SourceAccount).
  statement {
    sid       = "AllowGuardDutyEncrypt"
    effect    = "Allow"
    actions   = ["kms:GenerateDataKey", "kms:Encrypt"]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["guardduty.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

# Let GuardDuty (and only GuardDuty, scoped to this account) write into the bucket.
data "aws_iam_policy_document" "gd_bucket" {
  statement {
    sid       = "AllowGuardDutyGetBucketLocation"
    effect    = "Allow"
    actions   = ["s3:GetBucketLocation"]
    resources = [aws_s3_bucket.findings.arn]
    principals {
      type        = "Service"
      identifiers = ["guardduty.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
  statement {
    sid       = "AllowGuardDutyPutObject"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.findings.arn}/*"]
    principals {
      type        = "Service"
      identifiers = ["guardduty.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "gd_findings" {
  bucket = aws_s3_bucket.findings.id
  policy = data.aws_iam_policy_document.gd_bucket.json
}

# Bind detector -> bucket + key. GuardDuty validates write access at create time,
# so this must come after the bucket policy exists.
resource "aws_guardduty_publishing_destination" "s3" {
  detector_id     = var.guardduty_detector_id
  destination_arn = aws_s3_bucket.findings.arn
  kms_key_arn     = aws_kms_key.gd.arn

  depends_on = [aws_s3_bucket_policy.gd_findings]
}
