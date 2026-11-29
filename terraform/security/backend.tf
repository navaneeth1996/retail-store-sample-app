terraform {
  backend "s3" {
    bucket       = "retail-devsecops-tfstate-780233962660"
    key          = "security/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
