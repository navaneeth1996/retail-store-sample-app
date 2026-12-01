#!/usr/bin/env bash
# One-command(ish) deploy of the DevSecOps pipeline into a fresh AWS account.
# Prereqs + the 3 manual steps: see deploy/PREREQUISITES.md
#
# NOTE: the terraform modules are being parameterized (region/account/repo/cidrs
# are moving to variables). Steps marked [NEEDS-PARAM] rely on that work; until
# it lands, those applies use the module defaults.
set -euo pipefail
cd "$(dirname "$0")/.."                     # repo root
source deploy/config.env                    # your 4 inputs

# ---------- 0. preflight ----------
need() { command -v "$1" >/dev/null || { echo "MISSING TOOL: $1"; exit 1; }; }
for t in terraform aws kubectl helm gh python3 jq; do need "$t"; done
aws sts get-caller-identity >/dev/null || { echo "No valid AWS creds"; exit 1; }

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
STATE_BUCKET="${NAME_PREFIX}-tfstate-${ACCOUNT_ID}"
echo "account=$ACCOUNT_ID region=$AWS_REGION state=$STATE_BUCKET repo=$GITHUB_REPO"

# ---------- 1. bootstrap the Terraform state bucket (chicken-and-egg) ----------
if ! aws s3api head-bucket --bucket "$STATE_BUCKET" 2>/dev/null; then
  echo "creating state bucket $STATE_BUCKET"
  aws s3api create-bucket --bucket "$STATE_BUCKET" --region "$AWS_REGION" \
    $( [ "$AWS_REGION" = us-east-1 ] || echo --create-bucket-configuration LocationConstraint="$AWS_REGION" )
  aws s3api put-bucket-versioning --bucket "$STATE_BUCKET" --versioning-configuration Status=Enabled
  aws s3api put-public-access-block --bucket "$STATE_BUCKET" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi

# helper: init a module against the shared state bucket (backend can't use vars)
tf() {  # $1 = module dir, rest = extra -var args
  local dir="$1"; shift
  terraform -chdir="terraform/$dir" init -input=false -reconfigure \
    -backend-config="bucket=$STATE_BUCKET" \
    -backend-config="key=$dir/terraform.tfstate" \
    -backend-config="region=$AWS_REGION"
  terraform -chdir="terraform/$dir" apply -auto-approve \
    -var="region=$AWS_REGION" "$@"
}

# ---------- 2. terraform, in dependency order ----------  [NEEDS-PARAM]
tf security   -var="github_repo=$GITHUB_REPO"
tf eks/default                                   # incl. EBS CSI addon (being added)
tf siem
tf ir-trail
tf aitriage   -var="alert_email=$ALERT_EMAIL"

# capture outputs we need downstream
ROLE_ARN="$(terraform -chdir=terraform/security output -raw github_actions_role_arn)"
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# ---------- 3. cluster bootstrap (controllers + ArgoCD + policies) ----------
aws eks update-kubeconfig --name "$EKS_CLUSTER_NAME" --region "$AWS_REGION"
deploy/bootstrap-cluster.sh                      # helm installs + root-app (being added)

# ---------- 4. app secrets (kept out of git; random) ----------
deploy/make-secrets.sh                           # dtrack-db + dtrack-kek (being added)

# ---------- 5. GitHub repo variables (for the CI workflows) ----------
# DT's public API URL comes from the ArgoCD-created ALB (not Terraform):
DTRACK_URL="https://$(kubectl -n dependency-track get ingress dependency-track-api-public \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo PENDING)"
for kv in "AWS_REGION=$AWS_REGION" "AWS_ROLE_ARN=$ROLE_ARN" \
          "ECR_REGISTRY=$ECR_REGISTRY" "COSIGN_KMS=awskms:///alias/cosign-retail" \
          "DTRACK_URL=$DTRACK_URL"; do
  gh variable set "${kv%%=*}" --repo "$GITHUB_REPO" --body "${kv#*=}"
done

# ---------- 6. the manual steps no script can do ----------
cat <<EOF

============================================================================
 DEPLOY COMPLETE (infra). Now the 3 manual steps (see deploy/PREREQUISITES.md):
 1) Bedrock console -> enable Anthropic Claude model access.
 2) Confirm the SNS email sent to ${ALERT_EMAIL}.
 3) Dependency-Track UI -> change admin pw, create 'ci-pipeline' service account
    + 'github-actions' workload-identity provider + binding.
============================================================================
EOF
