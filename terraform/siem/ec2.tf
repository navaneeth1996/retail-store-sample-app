# Custom Wazuh config baked into the instance so a rebuild reprovisions it
# (Falco decoder + graded rules). Kept as files so they are reviewable/diffable.
locals {
  wazuh_decoder = file("${path.module}/files/local_decoder.xml")
  wazuh_rules   = file("${path.module}/files/local_rules.xml")
}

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

  # Self-install Wazuh all-in-one on first boot, then apply our Falco decoder,
  # graded rules, and the syslog <remote> listener. Logs to /var/log/wazuh-install.log.
  user_data = <<-EOT
    #!/bin/bash
    set -euxo pipefail
    cd /root
    curl -sO https://packages.wazuh.com/4.12/wazuh-install.sh
    bash wazuh-install.sh -a -i > /var/log/wazuh-install.log 2>&1

    echo '${base64encode(local.wazuh_decoder)}' | base64 -d > /var/ossec/etc/decoders/local_decoder.xml
    echo '${base64encode(local.wazuh_rules)}'   | base64 -d > /var/ossec/etc/rules/local_rules.xml

    sed -i 's#</ossec_config>#  <remote><connection>syslog</connection><port>514</port><protocol>tcp</protocol><allowed-ips>${local.vpc_cidr}</allowed-ips></remote>\n</ossec_config>#' /var/ossec/etc/ossec.conf

    sed -i 's#</ossec_config>#  <wodle name="aws-s3"><disabled>no</disabled><interval>10m</interval><run_on_start>yes</run_on_start><bucket type="guardduty"><name>${aws_s3_bucket.findings.bucket}</name></bucket></wodle>\n</ossec_config>#' /var/ossec/etc/ossec.conf

    systemctl restart wazuh-manager
  EOT

  tags = {
    Name    = var.name_prefix
    Project = "devsecops-lab"
  }
}
