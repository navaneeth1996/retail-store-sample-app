# Latest Amazon Linux 2023 AMI (x86_64)
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# Wazuh single-node (manager + indexer + dashboard) in a PRIVATE subnet.
resource "aws_instance" "wazuh" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = local.private_subnet
  vpc_security_group_ids      = [aws_security_group.wazuh.id]
  iam_instance_profile        = aws_iam_instance_profile.wazuh.name
  associate_public_ip_address = false # private; reached via SSM

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.indexer_volume_gb
    encrypted   = true
  }

  # Self-install Wazuh all-in-one on first boot. Logs to /var/log/wazuh-install.log.
  user_data = <<-EOT
    #!/bin/bash
    set -euxo pipefail
    cd /root
    curl -sO https://packages.wazuh.com/4.12/wazuh-install.sh
    bash wazuh-install.sh -a -i > /var/log/wazuh-install.log 2>&1
  EOT

  tags = {
    Name    = var.name_prefix
    Project = "devsecops-lab"
  }
}
