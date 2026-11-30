variable "region" {
  type    = string
  default = "us-east-1"
}

variable "name_prefix" {
  type    = string
  default = "ir-trail"
}

# The critical bucket whose object-level (data) events we capture. Default: the
# Terraform state bucket - low traffic, high value, a realistic disclosure target.
variable "monitored_bucket" {
  type    = string
  default = "retail-devsecops-tfstate-780233962660"
}

variable "log_retention_days" {
  type    = number
  default = 90
}
