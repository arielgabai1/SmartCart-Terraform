locals {
  cluster_name = "${var.project_name}-eks"
}

module "network" {
  source       = "../../modules/network"
  cluster_name = local.cluster_name
  vpc_cidr     = var.vpc_cidr
  az_count     = var.az_count
}

# eks depends on network for private subnets
module "eks" {
  source                 = "../../modules/eks"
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

# karpenter depends on eks for OIDC and cluster identity
module "karpenter" {
  source                    = "../../modules/karpenter"
  cluster_name              = module.eks.cluster_name
  cluster_arn               = module.eks.cluster_arn
  oidc_provider_arn         = module.eks.oidc_provider_arn
  oidc_issuer               = module.eks.oidc_issuer
  cluster_security_group_id = module.eks.cluster_security_group_id
}

# cdn is independent of eks - provisions S3, CloudFront, ACM, and Cloudflare DNS
module "cdn" {
  source = "../../modules/cdn"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
    cloudflare    = cloudflare
  }

  project_name       = var.project_name
  frontend_domain    = var.frontend_domain
  api_origin_domain  = var.api_origin_domain
  cloudflare_zone_id = var.cloudflare_zone_id
}

# gitops depends on eks for the ESO IRSA role, installs ArgoCD and bootstraps the app
module "gitops" {
  source                 = "../../modules/gitops"
  eso_role_arn           = module.eks.eso_role_arn
  aws_region             = var.aws_region
  argocd_domain          = var.argocd_domain
  gitops_repo_url        = var.gitops_repo_url
  gitops_username        = var.gitops_username
  secrets_manager_prefix = var.secrets_manager_prefix

  depends_on = [module.eks]
}
