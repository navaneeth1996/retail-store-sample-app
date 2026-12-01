#!/usr/bin/env bash
# Rewrite the gitops manifests for THIS account/fork (ArgoCD can't use TF vars),
# then commit + push to your fork so ArgoCD reads the rendered values.
# Needs ACCOUNT_ID and CERT_ARN in the env (deploy.sh exports them).
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.env
: "${ACCOUNT_ID:?run via deploy.sh (ACCOUNT_ID not set)}"
: "${CERT_ARN:?run via deploy.sh (CERT_ARN not set)}"

# The original lab's literals -> your values
OLD_REPO="navaneeth1996/retail-store-sample-app"
OLD_ACCT="780233962660"
OLD_CERT="arn:aws:acm:us-east-1:780233962660:certificate/be992939-da3c-4460-97ab-14ca61e79b38"
OLD_CIDRS="52.95.75.26/32,13.234.6.195/32"

sub() { grep -rl "$1" gitops 2>/dev/null | xargs -r sed -i "s#$1#$2#g"; }
sub "$OLD_REPO"  "$GITHUB_REPO"
sub "$OLD_ACCT"  "$ACCOUNT_ID"
sub "$OLD_CERT"  "$CERT_ARN"
sub "$OLD_CIDRS" "$ADMIN_CIDRS"
[ "$AWS_REGION" != "us-east-1" ] && sub "us-east-1" "$AWS_REGION" || true

if git diff --quiet gitops; then
  echo "gitops already rendered for $ACCOUNT_ID (no changes)"
else
  git add gitops
  git commit -m "chore(gitops): render manifests for account ${ACCOUNT_ID}"
  git push origin main
  echo "gitops rendered + pushed to your fork ($GITHUB_REPO)"
fi
