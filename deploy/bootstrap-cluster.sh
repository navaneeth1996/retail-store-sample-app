#!/usr/bin/env bash
# Cluster bootstrap: the pieces NOT installed by `terraform apply`.
# (The AWS Load Balancer Controller + cert-manager ARE installed by Terraform
#  via lib/eks -> enable_aws_load_balancer_controller / enable_cert_manager.)
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.env

aws eks update-kubeconfig --name "$EKS_CLUSTER_NAME" --region "$AWS_REGION"

# ---- EBS CSI driver (needed for the Dependency-Track PVC) ----
NG="$(aws eks list-nodegroups --cluster-name "$EKS_CLUSTER_NAME" --region "$AWS_REGION" --query 'nodegroups[0]' --output text)"
NODEROLE="$(aws eks describe-nodegroup --cluster-name "$EKS_CLUSTER_NAME" --region "$AWS_REGION" --nodegroup-name "$NG" --query 'nodegroup.nodeRole' --output text)"
aws iam attach-role-policy --role-name "${NODEROLE##*/}" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy 2>/dev/null || true
aws eks create-addon --cluster-name "$EKS_CLUSTER_NAME" --addon-name aws-ebs-csi-driver \
  --region "$AWS_REGION" 2>/dev/null || echo "ebs-csi addon already present"

# ---- helm repos ----
helm repo add argo https://argoproj.github.io/argo-helm      >/dev/null 2>&1 || true
helm repo add kyverno https://kyverno.github.io/kyverno       >/dev/null 2>&1 || true
helm repo add falcosecurity https://falcosecurity.github.io/charts >/dev/null 2>&1 || true
helm repo update >/dev/null

# ---- ArgoCD (wait so its CRDs exist before we apply the root Application) ----
helm upgrade --install argocd argo/argo-cd -n argocd --create-namespace \
  -f bootstrap/argocd-values.yaml --wait --timeout 10m

# ---- Kyverno (image-signature admission) + Falco (runtime) ----
helm upgrade --install kyverno kyverno/kyverno -n kyverno --create-namespace
helm upgrade --install falco falcosecurity/falco -n falco --create-namespace \
  -f bootstrap/falco-values.yaml

# ---- the GitOps root: ArgoCD takes over from here (pulls your rendered fork) ----
kubectl apply -f gitops/root-app.yaml

echo
echo "cluster bootstrap done. Verify:"
echo "  kubectl -n argocd get applications      # expect Synced/Healthy"
echo "  kubectl get pods -A | grep -E 'argocd|kyverno|falco|dependency-track'"
