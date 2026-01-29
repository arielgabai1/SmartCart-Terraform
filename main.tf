# VPC, subnets, NAT gateway, route tables
module "network" {
  source                  = "./modules/network"
  project_name            = var.project_name
  vpc_cidr                = var.network_config.vpc_cidr
  availability_zone_count = var.network_config.az_count
}

# EKS cluster, node group, IAM roles
module "compute" {
  source             = "./modules/compute"
  cluster_name       = var.eks_config.cluster_name
  cluster_version    = var.eks_config.version
  vpc_id             = module.network.vpc_id
  private_subnet_ids = module.network.private_subnet_ids
  node_instance_type = var.eks_config.instance_type
  node_scaling       = var.eks_config.scaling
}
