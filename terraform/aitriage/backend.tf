terraform {
  backend "s3" {
    bucket       = "retail-devsecops-tfstate-780233962660"
    key          = "aitriage/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}
