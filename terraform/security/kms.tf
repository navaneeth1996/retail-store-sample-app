data "aws_caller_identity" "current" {}

resource "aws_kms_key" "cosign" {
  description              = "cosign image signing key (retail-store devsecops lab)"
  key_usage                = "SIGN_VERIFY"
  customer_master_key_spec = "ECC_NIST_P256"
  deletion_window_in_days  = 7
}

resource "aws_kms_alias" "cosign" {
  name          = "alias/cosign-retail"
  target_key_id = aws_kms_key.cosign.key_id
}

output "cosign_kms_key_arn" { value = aws_kms_key.cosign.arn }