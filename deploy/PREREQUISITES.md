# Prerequisites & the unavoidable manual steps

Deploying this pipeline into a fresh AWS account is `./deploy/deploy.sh` **plus**
a few things no script can do for you. Read this once before deploying.

## Before you run deploy.sh
1. **Fork** this repo into your own GitHub org (the OIDC trust and the ArgoCD
   `repoURL`s must point at a repo you control).
2. **Tools on your machine:** `terraform`, `aws` CLI v2, `kubectl`, `helm`, `gh`
   (GitHub CLI, logged in), `python3`, `jq`. deploy.sh checks these.
3. **AWS credentials** for the target account with admin-level access
   (`aws sts get-caller-identity` must succeed).
4. **Copy `config.env.example` to `config.env`** and fill in the 4 inputs.

## The 3 manual steps deploy.sh will pause and ask you to do
These require a console toggle, an inbox, or a web UI - they cannot be scripted:

1. **Enable Amazon Bedrock model access** (once per account):
   Bedrock console -> Model access -> enable the Anthropic Claude models
   (Opus / Sonnet / Haiku). Without this, the AI triage/IR agents get AccessDenied.

2. **Confirm the SNS email subscription**:
   After the `aitriage` stack deploys, AWS emails `ALERT_EMAIL` a confirmation
   link. Click it, or no alerts are delivered.

3. **Dependency-Track first-login + Workload Identity** (DT web UI):
   - Log in (admin/admin), change the password.
   - Access Management -> Service Accounts: create `ci-pipeline`
     (perms BOM_UPLOAD + PROJECT_CREATION_UPLOAD; no API key).
   - Workload Identity Providers: create `github-actions`
     (issuer `https://token.actions.githubusercontent.com`, audience = your DT URL).
   - Add a binding on `ci-pipeline`: subject prefix `repo:<your-org-immutable-id>/*`.

## One-way doors / notes
- **Teardown** before the account expires: `./deploy/destroy.sh` (or
  `terraform destroy` per module in reverse order) + delete the state bucket.
- The GitHub OIDC `sub` uses GitHub's **immutable-ID** form
  (`repo:owner@<id>/repo@<id>:*`); deploy.sh discovers/sets this from your fork.
