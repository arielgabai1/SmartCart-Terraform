locals {
  cluster_name = "${var.project_name}-eks"
}

module "network" {
  source       = "./modules/network"
  cluster_name = local.cluster_name
  vpc_cidr     = var.vpc_cidr
  az_count     = var.az_count
}

module "compute" {
  source                 = "./modules/compute"
  cluster_name           = local.cluster_name
  cluster_version        = var.eks_version
  private_subnet_ids     = module.network.private_subnet_ids
  instance_type          = var.instance_type
  desired_nodes          = var.desired_nodes
  min_nodes              = var.min_nodes
  max_nodes              = var.max_nodes
  admin_user_arn         = var.admin_user_arn
  cicd_role_arn          = var.cicd_role_arn
  secrets_manager_prefix = var.secrets_manager_prefix
}

module "cdn" {
  source = "./modules/cdn"

  project_name        = var.project_name
  frontend_domain     = var.frontend_domain
  api_origin_domain   = var.api_origin_domain
  acm_certificate_arn = aws_acm_certificate_validation.cdn.certificate_arn
}
