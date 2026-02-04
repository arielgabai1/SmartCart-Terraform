# Derive cluster name from project
locals {
  cluster_name = "${var.project_name}-eks"
}

# VPC, subnets, NAT gateway
module "network" {
  source       = "./modules/network"
  project_name = var.project_name
  cluster_name = local.cluster_name
  vpc_cidr     = var.vpc_cidr
  az_count     = var.az_count
}

# EKS cluster and node group
module "compute" {
  source             = "./modules/compute"
  cluster_name       = local.cluster_name
  cluster_version    = var.eks_version
  private_subnet_ids = module.network.private_subnet_ids
  instance_type      = var.instance_type
  desired_nodes      = var.desired_nodes
  min_nodes          = var.min_nodes
  max_nodes          = var.max_nodes
  admin_user_arn     = var.admin_user_arn
  cicd_role_arn      = var.cicd_role_arn
  region                 = var.aws_region
  secrets_manager_prefix = var.secrets_manager_prefix
}
