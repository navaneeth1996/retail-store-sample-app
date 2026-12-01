# DevSecOps & AI-Security Pipeline (this fork)

> This repository is a fork of the [`aws-containers/retail-store-sample-app`](https://github.com/aws-containers/retail-store-sample-app).
> The upstream project is a vanilla microservices demo. **This fork wraps a
> complete, defense-in-depth DevSecOps pipeline, runtime security stack, and two
> AI-security agent systems around that app** — built end-to-end on AWS/EKS as a
> hands-on study of modern cloud security engineering.
>
> It is a **learning/lab build in a burner account**, deliberately honest about
> what is production-grade and what is still a gap (see *Known gaps & roadmap*).

---

## What this adds, in one picture

```
Developer ──commit──► GitHub (fork)
   │  gitleaks (secret scan)
   ▼
GitHub Actions CI  ──OIDC (no static keys)──► AWS
   ├─ Trivy fs/image (SCA + CVE)
   ├─ syft  → CycloneDX SBOM ──► Dependency-Track (continuous vuln tracking)
   ├─ cosign (KMS) sign image
   └─ push by digest ──► private ECR (immutable tags) ──► Amazon Inspector (CVE+SBOM)
                                      │
Terraform (IaC) + Trivy IaC scan ──► AWS infra (VPC/EKS/RDS/Dynamo/ElastiCache/MQ)
                                      │
                 ArgoCD GitOps ──► EKS  ◄── Kyverno admission: verify cosign signature
                                      │        (unsigned image = DENIED)
                                      ├─ Falco (eBPF runtime detection)
                                      ├─ GuardDuty (account/EKS threat detection)
                                      └─ logs/alerts ─► Wazuh SIEM (EC2)
                                                           │
   CloudTrail (multi-region + S3 data events) ─────────────┤
                                                           ▼
                            AI layer (Amazon Bedrock / Claude)
         ┌───────────────────────────────┬──────────────────────────────┐
         │  AI Triage (Lambda)            │  IR multi-agent (Strands)     │
         │  Wazuh+CloudTrail ─► Bedrock   │  Athena-over-CloudTrail graph │
         │  ─► triaged alert ─► SNS       │  investigate→impact→postmortem│
         └───────────────────────────────┴──────────────────────────────┘
```

---

## The DevSecOps pipeline (shift-left → runtime → detect)

| # | Stage | Control added | Where it lives |
|---|---|---|---|
| 1 | Secret scanning | **gitleaks** in CI (full-history on dispatch), `.gitleaks.toml` allowlist for upstream sample creds | `.github/workflows/`, `.gitleaks.toml` |
| 2 | Supply-chain CI | **keyless GitHub→AWS OIDC** (no static keys), Trivy fs + image scan, **syft SBOM**, **cosign KMS signing**, push-by-digest | `.github/workflows/build-sign-push.yml` |
| 3 | Private registry | **Private ECR** (immutable tags, KMS), **Amazon Inspector** enhanced scanning (CVE + SBOM) | `terraform/security/` |
| 4 | IaC scanning | **Trivy config** on all Terraform, report-only gate | `.github/workflows/iac-scan.yml` |
| 5 | Infra as code | **Terraform** for VPC/EKS/RDS/DynamoDB/ElastiCache/MQ; **remote S3 state**; plan-on-PR / apply-on-merge OIDC roles | `terraform/` |
| 6 | GitOps delivery + admission | **ArgoCD** app-of-apps; **Kyverno `ImageValidatingPolicy`** verifies cosign signatures — **unsigned images are denied** | `gitops/`, `bootstrap/` |
| 7 | Runtime detection | **Falco** (eBPF) + custom rules (shell-in-pod, etc.), Falcosidekick → Wazuh | `bootstrap/falco-values.yaml`, `gitops/falco-rules/` |
| 8 | SIEM | **Wazuh** (EC2): custom Falco JSON decoder + graded rules; ingests **GuardDuty** findings via the native `aws-s3` wodle | `terraform/siem/` |
| 9 | Continuous SCA | **OWASP Dependency-Track** (in-cluster via ArgoCD): consumes CycloneDX SBOMs, re-scores against new CVEs **without rebuild**; CI uploads via **keyless OIDC workload-identity** | `gitops/apps/dependency-track*.yaml` |
| 10 | Cloud threat detection | **Amazon GuardDuty** → findings to S3 (KMS) → Wazuh | `terraform/aitriage/gd.tf` |

Every rule/control was deployed and **verified** (e.g., signed pod admitted vs unsigned busybox denied; a `kubectl exec` shell raising a graded Wazuh alert; 485 GuardDuty findings ingested; SBOMs appearing as DT projects).

---

## The AI-security layer (Amazon Bedrock / Claude)

### 1. Unified AI triage (`terraform/aitriage/`)
A single Lambda that AI-triages security events from **two sources** — Wazuh
high-severity alerts (via an SQS integration) and **CloudTrail risky-action**
events (via EventBridge) — through one **Bedrock Converse** call with an
**injection-hardened prompt** and **structured output**. It keeps **authoritative
MITRE IDs (from the data) separate from the model's correlation (judgment)** and
publishes a graded verdict to SNS. Verified end-to-end (4 invocations, 0 errors,
emails delivered).

### 2. Multi-agent Incident Response (`investigation/`)
A **Strands** multi-agent system that investigates a leaked-credential incident:
a deterministic **Graph** of specialist agents — `setup → investigate → impact →
postmortem → cleanup` — that stands up an **ephemeral Athena table over
multi-region CloudTrail (incl. S3 data events)**, runs a vetted query set
(`investigation/queries/`), and writes a blameless postmortem. Design principle
throughout: **scanners/queries are ground truth; the LLM reasons but never
invents; destructive remediation stays behind a human-approval hook.** The
read-only half is built and proven against a real captured incident; gated
remediation is designed.

Supporting detection infra: a dedicated **multi-region CloudTrail with S3
object-level data events** on the critical (state) bucket (`terraform/ir-trail/`).

---

## Repository layout (what this fork adds)

```
terraform/
  security/     private ECR + Inspector + GitHub OIDC + cosign KMS + CI roles
  siem/         Wazuh SIEM (EC2) + Falco decoder/rules + GuardDuty findings bucket
  aitriage/     AI triage Lambda (Bedrock) + SNS/SQS/EventBridge + GuardDuty export
  ir-trail/     multi-region CloudTrail + S3 data events (IR data source)
  eks/default, lib/*   cluster + datastores (extended from upstream)
gitops/         ArgoCD app-of-apps, Kyverno signature policy, Falco rules, DT
.github/workflows/   build-sign-push, iac-scan, terraform-ci
investigation/  Strands IR agent (queries/, learn/ chapters, agents.py)
bootstrap/      Helm values (ArgoCD, Falco)
deploy/         portable redeploy: config.env, deploy.sh, PREREQUISITES.md, REDEPLOY.md
```

---

## Deploying it in a fresh account
See **[`deploy/PREREQUISITES.md`](deploy/PREREQUISITES.md)** and
**[`deploy/REDEPLOY.md`](deploy/REDEPLOY.md)**. Short version: fork → fill
`deploy/config.env` (region, your GitHub repo, your admin IP, an email) →
`./deploy/deploy.sh` → three console steps (enable Bedrock model access, confirm
the SNS email, Dependency-Track workload-identity setup). Terraform is
parameterized (account via caller-identity, partial S3 backends); gitops value
substitution and the few still-manual AWS resources are documented in `REDEPLOY.md`.

---

## Security design principles applied
- **Private by default; auth as a release gate.** Admin planes (ArgoCD,
  Dependency-Track) are IP-restricted HTTPS, never `0.0.0.0/0`; datastores stay
  private. The one intentional public surface (DT's CI upload API) is a separate
  ALB exposing **only** two OIDC-gated endpoints.
- **No long-lived credentials.** GitHub→AWS and GitHub→Dependency-Track both use
  **keyless OIDC federation**; cosign signs with a **KMS** key.
- **Ground truth vs judgment.** AI components treat logs/scanner output as the
  source of truth and the LLM as advisory; untrusted log content is handled as a
  prompt-injection surface.
- **Fail-safe operations.** Destructive IR actions are gated behind human
  approval; new detection rules are baselined in count/observe mode first.

---

## Known gaps & roadmap (honest scope)
This is a lab; these are deliberately-tracked gaps, not oversights:
- **SAST not implemented** — Stage-2 CodeQL + Dependabot + branch protection were planned, not enabled.
- **No `NetworkPolicy`** (flat pod network) and **Pod Security `restricted` not enforced** at admission — the main lateral-movement/container-escape hardening still open.
- **No dependency proxy** (CodeArtifact) — deps pulled from public upstreams.
- **IMDS hop-limit, mTLS, and AWS WAF** not yet applied.
- **Gated IR remediation** designed but not built; **some infra still manual** (EBS CSI addon, GuardDuty detector, ACM cert) — see `deploy/REDEPLOY.md` *Known gaps*.

---

## Tech
AWS EKS · ECR · Inspector · GuardDuty · CloudTrail · Athena · KMS · Lambda · SNS/SQS ·
EventBridge · Amazon Bedrock (Claude) · Terraform · ArgoCD · Kyverno · Falco ·
Wazuh · OWASP Dependency-Track · cosign · syft · Trivy · gitleaks · Strands (multi-agent).

*App functionality and service details: see the original README and upstream docs.*
