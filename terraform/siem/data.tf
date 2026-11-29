# Discover the existing EKS cluster's networking so Wazuh co-locates in its VPC.
data "aws_eks_cluster" "this" {
  name = var.eks_cluster_name
}

# Private subnets in that VPC (the sample's VPC module tags them for internal ELB).
data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_eks_cluster.this.vpc_config[0].vpc_id]
  }
  tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}

data "aws_vpc" "this" {
  id = data.aws_eks_cluster.this.vpc_config[0].vpc_id
}

locals {
  vpc_id         = data.aws_eks_cluster.this.vpc_config[0].vpc_id
  node_sg_id     = data.aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  vpc_cidr       = data.aws_vpc.this.cidr_block
  private_subnet = data.aws_subnets.private.ids[0]
}
