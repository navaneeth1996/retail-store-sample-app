# OIDC roles the terraform-ci GitHub Actions pipeline assumes.
#   terraform-plan  : read-only, PR runs only  -> computes plans, cannot change infra
#   terraform-apply : privileged, main branch only -> applies after merge
# Both reuse the GitHub OIDC provider (aws_iam_openid_connect_provider.github)
# and var.github_repo already defined in this security module.

locals {
  tf_state_bucket = "retail-devsecops-tfstate-${data.aws_caller_identity.current.account_id}"
  repo_sub        = "repo:${split("/", var.github_repo)[0]}@*/${split("/", var.github_repo)[1]}@*"
}

# Shared: read/write the state object + S3-native lock
data "aws_iam_policy_document" "tf_state_access" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.tf_state_bucket}"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${local.tf_state_bucket}/*"]
  }
}

# ---------- PLAN role: read-only, PRs only ----------
data "aws_iam_policy_document" "tf_plan_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.repo_sub}:pull_request"]
    }
  }
}

resource "aws_iam_role" "tf_plan" {
  name               = "terraform-plan"
  assume_role_policy = data.aws_iam_policy_document.tf_plan_trust.json
}

resource "aws_iam_role_policy_attachment" "tf_plan_ro" {
  role       = aws_iam_role.tf_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "tf_plan_state" {
  name   = "tf-state-access"
  role   = aws_iam_role.tf_plan.id
  policy = data.aws_iam_policy_document.tf_state_access.json
}

# ---------- APPLY role: privileged, main branch only ----------
data "aws_iam_policy_document" "tf_apply_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.repo_sub}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "tf_apply" {
  name               = "terraform-apply"
  assume_role_policy = data.aws_iam_policy_document.tf_apply_trust.json
}

# PowerUser (everything except IAM) + a targeted IAM block (siem creates the Wazuh instance role)
resource "aws_iam_role_policy_attachment" "tf_apply_power" {
  role       = aws_iam_role.tf_apply.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "tf_apply_iam" {
  statement {
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:TagRole", "iam:ListRolePolicies",
      "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:ListAttachedRolePolicies",
      "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:GetRolePolicy",
      "iam:CreateInstanceProfile", "iam:DeleteInstanceProfile", "iam:GetInstanceProfile",
      "iam:AddRoleToInstanceProfile", "iam:RemoveRoleFromInstanceProfile", "iam:PassRole",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "tf_apply_iam" {
  name   = "tf-apply-iam"
  role   = aws_iam_role.tf_apply.id
  policy = data.aws_iam_policy_document.tf_apply_iam.json
}

resource "aws_iam_role_policy" "tf_apply_state" {
  name   = "tf-state-access"
  role   = aws_iam_role.tf_apply.id
  policy = data.aws_iam_policy_document.tf_state_access.json
}

output "terraform_plan_role_arn" {
  value = aws_iam_role.tf_plan.arn
}

output "terraform_apply_role_arn" {
  value = aws_iam_role.tf_apply.arn
}
