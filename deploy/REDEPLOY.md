# Redeploying this pipeline into a NEW AWS account

The Terraform modules are **parameterized** (account id via caller-identity;
region/github_repo as variables; partial S3 backends). `deploy/deploy.sh`
orchestrates the automated parts. This file covers the parts that are **manual
or untestable** (gitops value substitution, a few still-manual AWS resources,
and the 3 console steps). Follow it top to bottom.

Inputs come from `deploy/config.env` (copy from `config.env.example`):
`AWS_REGION, GITHUB_REPO, ADMIN_CIDRS, ALERT_EMAIL, NAME_PREFIX, EKS_CLUSTER_NAME`.

---

## Step 0 - prerequisites
See `deploy/PREREQUISITES.md` (tools, a GitHub fork you own, admin AWS creds).

## Step 1 - state bucket + Terraform (automated by deploy.sh)
`deploy.sh` creates the state bucket and applies modules in order using partial
backends (`-backend-config`). Order: `security -> eks/default -> siem ->
ir-trail -> aitriage`.

## Step 2 - still-manual AWS resources (not yet in Terraform)
These were created by CLI in the original account; run them once in the new one
(or port them into Terraform later - see "Known gaps"):

**a) EBS CSI driver (EKS needs it for the Dependency-Track PVC):**
```bash
NODEROLE=$(aws eks describe-nodegroup --cluster-name "$EKS_CLUSTER_NAME" --region "$AWS_REGION" \
  --nodegroup-name "$(aws eks list-nodegroups --cluster-name "$EKS_CLUSTER_NAME" --region "$AWS_REGION" --query 'nodegroups[0]' --output text)" \
  --query 'nodegroup.nodeRole' --output text)
aws iam attach-role-policy --role-name "${NODEROLE##*/}" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy
aws eks create-addon --cluster-name "$EKS_CLUSTER_NAME" --addon-name aws-ebs-csi-driver --region "$AWS_REGION"
```

**b) GuardDuty detector** (aitriage/gd.tf references it via `var.guardduty_detector_id`):
```bash
DETECTOR=$(aws guardduty create-detector --enable --finding-publishing-frequency FIFTEEN_MINUTES \
  --region "$AWS_REGION" --query DetectorId --output text)
# re-apply aitriage with the new id:
terraform -chdir=terraform/aitriage apply -auto-approve \
  -var="region=$AWS_REGION" -var="alert_email=$ALERT_EMAIL" -var="guardduty_detector_id=$DETECTOR"
```

**c) Self-signed ACM cert** for the ArgoCD / Dependency-Track HTTPS ingresses:
```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -keyout /tmp/tls.key -out /tmp/tls.crt -subj "/CN=devsecops.lab.local"
CERT_ARN=$(aws acm import-certificate --certificate fileb:///tmp/tls.crt \
  --private-key fileb:///tmp/tls.key --region "$AWS_REGION" --query CertificateArn --output text)
echo "CERT_ARN=$CERT_ARN"   # you need this in Step 3
rm -f /tmp/tls.key /tmp/tls.crt
```

## Step 3 - render the gitops manifests for YOUR account (the find/replace)
The ArgoCD `Application`/ingress YAML can't take Terraform variables, so replace
the original account's literals with yours. Run this from the repo root with
`CERT_ARN` from Step 2c and `config.env` sourced:

```bash
OLD_REPO="navaneeth1996/retail-store-sample-app"
OLD_ACCT="780233962660"
OLD_CERT="arn:aws:acm:us-east-1:780233962660:certificate/be992939-da3c-4460-97ab-14ca61e79b38"
OLD_CIDRS="52.95.75.26/32,13.234.6.195/32"

grep -rl "$OLD_REPO" gitops | xargs sed -i "s#$OLD_REPO#$GITHUB_REPO#g"
grep -rl "$OLD_ACCT" gitops | xargs sed -i "s#$OLD_ACCT#$ACCOUNT_ID#g"
grep -rl "$OLD_CERT" gitops | xargs sed -i "s#$OLD_CERT#$CERT_ARN#g"
grep -rl "$OLD_CIDRS" gitops | xargs sed -i "s#$OLD_CIDRS#$ADMIN_CIDRS#g"
# also the region if you changed it:
[ "$AWS_REGION" != us-east-1 ] && grep -rl 'us-east-1' gitops | xargs sed -i "s#us-east-1#$AWS_REGION#g"
```
What each replacement fixes:
| Original literal | Appears in | Becomes |
|---|---|---|
| `navaneeth1996/retail-store-sample-app` | root-app + apps/*.yaml `repoURL` | your fork |
| `780233962660` | services.yaml (ECR image registry), verify-ecr-image-signatures.yaml, dependency-track*.yaml | your account id |
| ACM cert ARN | dependency-track.yaml, api-ingress.yaml | your Step-2c cert |
| `52.95.75.26/32,13.234.6.195/32` | dependency-track.yaml `inbound-cidrs`, bootstrap/argocd-values.yaml | your `ADMIN_CIDRS` |

**Commit and push** the rendered gitops to your fork (ArgoCD reads from the repo).

## Step 4 - cluster bootstrap (helm + ArgoCD + root-app)
Install controllers and the GitOps root (values live in `bootstrap/`):
```bash
aws eks update-kubeconfig --name "$EKS_CLUSTER_NAME" --region "$AWS_REGION"
# AWS Load Balancer Controller + cert-manager (per their install docs), then:
helm install argocd argo/argo-cd  -n argocd  --create-namespace -f bootstrap/argocd-values.yaml
helm install kyverno kyverno/kyverno -n kyverno --create-namespace
helm install falco  falcosecurity/falco -n falco --create-namespace -f bootstrap/falco-values.yaml
kubectl apply -f gitops/root-app.yaml
```

## Step 5 - app secrets (random; never in git)
```bash
kubectl create namespace dependency-track --dry-run=client -o yaml | kubectl apply -f -
kubectl -n dependency-track create secret generic dtrack-db \
  --from-literal=username=dtrack --from-literal=password="$(openssl rand -hex 24)" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n dependency-track create secret generic dtrack-kek \
  --from-literal=kek="$(openssl rand -base64 32)" --dry-run=client -o yaml | kubectl apply -f -
```

## Step 6 - GitHub repo variables (deploy.sh does this)
`AWS_REGION, AWS_ROLE_ARN (TF output), ECR_REGISTRY, COSIGN_KMS, DTRACK_URL (kubectl)`.

## Step 7 - the 3 console/manual steps (see PREREQUISITES.md)
1. Enable Bedrock Claude model access.
2. Confirm the SNS email.
3. Dependency-Track UI: change admin pw; create `ci-pipeline` service account +
   `github-actions` workload-identity provider (audience = your DT ALB URL) + binding
   (`sub` prefix = your repo's immutable-ID form, e.g. `repo:<org>@<id>/*`).

## Step 8 - Wazuh IR integration (if you use the aitriage SQS path)
The Falco decoder/rules + syslog `<remote>` + aws-s3 wodle are baked into the
Wazuh `user_data` already. The `custom-sqs-triage` integration script is in
`terraform/aitriage/wazuh/` but is deployed to the box via SSM, not user_data -
copy it to `/var/ossec/integrations/` + add the `<integration>` block, or (better)
bake it into `terraform/siem/ec2.tf` user_data like the decoder/rules.

## Step 9 - IR agent (Strands) paths
`investigation/learn/agents.py` + `ch3_athena_tool.py` hardcode the account id and
`/home/navnitkv/...` paths. Set these from env (REPO root, ACCOUNT_ID, REGION) or
edit the constants before running in a new environment.

---

## Known gaps to port into Terraform later (to remove manual Step 2)
- EBS CSI addon + node-role policy -> `aws_eks_addon` + IRSA in `terraform/lib/eks`.
- GuardDuty detector -> manage `aws_guardduty_detector` (drop the hardcoded `var.guardduty_detector_id` default).
- ACM self-signed cert -> `tls_*` + `aws_acm_certificate` resources.
- Wazuh `custom-sqs-triage` -> user_data (Step 8).
- `agents.py`/`ch3` paths -> env-driven (Step 9).

## Teardown (before the burner expires)
`terraform destroy` each module in reverse order (aitriage -> ir-trail -> siem ->
eks/default -> security), delete the GuardDuty detector, empty+delete the state
and logs buckets, and `kubectl delete` the cluster add-ons if the cluster outlives TF.
