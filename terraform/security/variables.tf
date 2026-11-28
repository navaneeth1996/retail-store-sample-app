variable "region" {
  type    = string
  default = "us-east-1"
}
variable "github_repo" {
  description = "owner/repo that CI runs from (for the OIDC trust policy)"
  type        = string
  default     = "navaneeth1996/retail-store-sample-app"
}
variable "service_names" {
  description = "Services that get a private ECR repo"
  type        = list(string)
  default     = ["ui", "catalog", "cart", "orders", "checkout"]
}
