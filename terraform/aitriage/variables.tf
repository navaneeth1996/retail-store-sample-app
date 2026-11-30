variable "region" {
  type    = string
  default = "us-east-1"
}

variable "name_prefix" {
  type    = string
  default = "ai-triage"
}

variable "alert_email" {
  description = "Email address to receive triage verdicts (SNS subscription; you confirm it)."
  type        = string
}

variable "model_id" {
  type    = string
  default = "global.anthropic.claude-sonnet-5-5"
}

variable "min_wazuh_level" {
  description = "Only Wazuh alerts at/above this level invoke the Lambda (defense-in-depth; Wazuh also filters at source)."
  type        = number
  default     = 10
}

variable "cloudtrail_event_names" {
  description = "Risky CloudTrail API actions that trigger triage (Source A)."
  type        = list(string)
  default = [
    "AuthorizeSecurityGroupIngress", "CreateUser", "CreateAccessKey",
    "AttachRolePolicy", "PutRolePolicy", "UpdateAssumeRolePolicy",
    "DeleteTrail", "StopLogging", "DeleteFlowLogs", "PutBucketPolicy",
    "DisableKey",
  ]
}
