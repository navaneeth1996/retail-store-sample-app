resource "aws_security_group" "wazuh" {
  name_prefix = "${var.name_prefix}-"
  description = "Wazuh SIEM: ingest from EKS nodes only; management via SSM (no public ingress)"
  vpc_id      = local.vpc_id

  # Falco/Falcosidekick syslog -> Wazuh, ONLY from the cluster nodes
  ingress {
    description     = "syslog TCP from EKS nodes"
    from_port       = 514
    to_port         = 514
    protocol        = "tcp"
    security_groups = [local.node_sg_id]
  }
  ingress {
    description     = "syslog UDP from EKS nodes"
    from_port       = 514
    to_port         = 514
    protocol        = "udp"
    security_groups = [local.node_sg_id]
  }

  # Wazuh agent comms/enrollment, only from the nodes (if you add agents later)
  ingress {
    description     = "Wazuh agent 1514/1515 from EKS nodes"
    from_port       = 1514
    to_port         = 1515
    protocol        = "tcp"
    security_groups = [local.node_sg_id]
  }

  # Outbound: Wazuh needs to reach AWS APIs (S3/SQS for findings), updates, falcoctl
  egress {
    description = "all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.name_prefix}-sg"
    Project = "devsecops-lab"
  }
}
