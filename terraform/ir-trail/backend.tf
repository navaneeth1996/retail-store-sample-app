terraform {
  backend "s3" {
    encrypt      = true
    use_lockfile = true
    # bucket / key / region are passed by deploy/deploy.sh via -backend-config
    # (Terraform backends cannot interpolate variables).
  }
}
