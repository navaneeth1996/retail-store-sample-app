variable "region" {
  type    = string
  default = "us-east-1"
}

variable "eks_cluster_name" {
  description = "Existing EKS cluster to co-locate Wazuh with (reuse its VPC; nodes reach Wazuh on 514/1514)"
  type        = string
  default     = "retail-store"
}

variable "instance_type" {
  description = "Wazuh single-node size (indexer is memory-hungry)"
  type        = string
  default     = "t3.xlarge"
}

variable "indexer_volume_gb" {
  description = "EBS gp3 volume for Wazuh indices"
  type        = number
  default     = 50
}

variable "name_prefix" {
  type    = string
  default = "wazuh-siem"
}

variable "guardduty_detector_id" {
  description = "Existing GuardDuty detector id (enabled via CLI) to attach the S3 export to"
  type        = string
  default     = "6cd113d71e049806a6b5ee5dd62139c5"
}
