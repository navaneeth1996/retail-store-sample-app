terraform {
  backend "s3" {
    bucket       = "retail-devsecops-tfstate-780233962660"
    key          = "eks-default/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
