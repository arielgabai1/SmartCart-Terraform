# Network
output "vpc_id" {
  description = "VPC ID"
  value       = module.network.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs (for nodes)"
  value       = module.network.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnet IDs (for load balancers)"
  value       = module.network.public_subnet_ids
}

# EKS
output "cluster_name" {
  description = "EKS cluster name"
  value       = module.compute.cluster_name
}

output "cluster_endpoint" {
  description = "EKS API endpoint"
  value       = module.compute.cluster_endpoint
}

# Run this to configure kubectl
output "configure_kubectl" {
  description = "kubectl config command"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}
