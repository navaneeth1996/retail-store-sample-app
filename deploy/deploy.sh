#!/usr/bin/env bash
# One-command(ish) deploy of the DevSecOps pipeline into a fresh AWS account.
# Run it from a clone of YOUR fork. See deploy/PREREQUISITES.md + deploy/REDEPLOY.md.
# NOTE: this has NOT been run end-to-end in a clean account - deploy in stages and
# verify at each checkpoint (the echo lines). Expect to fix a small thing or two.
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.env

# ---------- 0. preflight ----------
need() { command -v "$1" >/dev/null || { echo "MISSING TOOL: $1"; exit 1; }; }
for t in terraform aws kubectl helm gh python3 jq openssl git; do need "$t"; done
aws sts get-caller-identity >/dev/null || { echo "No valid AWS creds"; exit 1; }

export ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
STATE_BUCKET="${NAME_PREFIX}-tfstate-${ACCOUNT_ID}"
echo "account=$ACCOUNT_ID region=$AWS_REGION state=$STATE_BUCKET repo=$GITHUB_REPO"

# ---------- 1. Terraform state bucket (chicken-and-egg; created out of band) ----------
if ! aws s3api head-bucket --bucket "$STATE_BUCKET" 2>/dev/null; then
  echo "creating state bucket $STATE_BUCKET"
  aws s3api create-bucket --bucket "$STATE_BUCKET" --region "$AWS_REGION" \
    $( [ "$AWS_REGION" = us-east-1 ] || echo --create-bucket-configuration LocationConstraint="$AWS_REGION" )
  aws s3api put-bucket-versioning --bucket "$STATE_BUCKET" --versioning-configuration Status=Enabled
  aws s3api put-public-access-block --bucket "$STATE_BUCKET" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi

# init+apply a module against the shared bucket (partial backend)
tf() {  # $1=module dir, rest=extra -var
  local dir="$1"; shift
  terraform -chdir="terraform/$dir" init -input=false -reconfigure \
    -backend-config="bucket=$STATE_BUCKET" -backend-config="key=$dir/terraform.tfstate" \
    -backend-config="region=$AWS_REGION"
  terraform -chdir="terraform/$dir" apply -auto-approve -var="region=$AWS_REGION" "$@"
}

# ---------- 2. self-signed ACM cert for the HTTPS admin ingresses ----------
export CERT_ARN="$(aws acm list-certificates --region "$AWS_REGION" \
  --query "CertificateSummaryList[?DomainName=='devsecops.lab.local'].CertificateArn | [0]" --output text 2>/dev/null)"
if [ -z "$CERT_ARN" ] || [ "$CERT_ARN" = None ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout /tmp/tls.key -out /tmp/tls.crt -subj "/CN=devsecops.lab.local" 2>/dev/null
  export CERT_ARN="$(aws acm import-certificate --certificate fileb:///tmp/tls.crt --private-key fileb:///tmp/tls.key --region "$AWS_REGION" --query CertificateArn --output text)"
  rm -f /tmp/tls.key /tmp/tls.crt
fi
echo "cert=$CERT_ARN"

# ---------- 3. Terraform: infra + security (installs ALB controller + cert-manager too) ----------
tf security   -var="github_repo=$GITHUB_REPO"
tf eks/default

# ---------- 4. GuardDuty detector (aitriage/gd.tf needs its id) ----------
DETECTOR="$(aws guardduty list-detectors --region "$AWS_REGION" --query 'DetectorIds[0]' --output text)"
if [ -z "$DETECTOR" ] || [ "$DETECTOR" = None ]; then
  DETECTOR="$(aws guardduty create-detector --enable --finding-publishing-frequency FIFTEEN_MINUTES --region "$AWS_REGION" --query DetectorId --output text)"
fi
echo "guardduty detector=$DETECTOR"

# ---------- 5. Terraform: siem, ir-trail, aitriage ----------
tf siem
tf ir-trail
tf aitriage -var="alert_email=$ALERT_EMAIL" -var="guardduty_detector_id=$DETECTOR"

# ---------- 6. render gitops for this account + push to your fork ----------
deploy/render-gitops.sh
echo "CHECKPOINT: gitops pushed. (ArgoCD will read it after bootstrap.)"

# ---------- 7. cluster bootstrap (EBS CSI + ArgoCD/Kyverno/Falco + root-app) ----------
deploy/bootstrap-cluster.sh
echo "CHECKPOINT: run 'kubectl -n argocd get applications' - wait for Synced/Healthy before continuing"

# ---------- 8. app secrets (random; never in git) ----------
deploy/make-secrets.sh

# ---------- 9. GitHub repo variables for the CI workflows ----------
ROLE_ARN="$(terraform -chdir=terraform/security output -raw github_actions_role_arn)"
DTRACK_URL="https://$(kubectl -n dependency-track get ingress dependency-track-api-public \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo PENDING)"
for kv in "AWS_REGION=$AWS_REGION" "AWS_ROLE_ARN=$ROLE_ARN" \
          "ECR_REGISTRY=${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com" \
          "COSIGN_KMS=awskms:///alias/cosign-retail" "DTRACK_URL=$DTRACK_URL"; do
  gh variable set "${kv%%=*}" --repo "$GITHUB_REPO" --body "${kv#*=}"
done

# ---------- 10. the 3 manual steps no script can do ----------
cat <<EOF

============================================================================
 INFRA DEPLOYED. Now the 3 manual steps (deploy/PREREQUISITES.md):
 1) Bedrock console -> enable Anthropic Claude model access (Opus/Sonnet/Haiku).
 2) Confirm the SNS subscription email sent to ${ALERT_EMAIL}.
 3) Dependency-Track UI (${DTRACK_URL}): change admin pw; create 'ci-pipeline'
    service account + 'github-actions' workload-identity provider (audience =
    that DT URL) + binding (subject prefix = your repo's immutable-ID form).
============================================================================
EOF
