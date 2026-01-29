output "cluster_name" {
  description = "EKS cluster name"
  value       = module.compute.cluster_name
}

output "configure_kubectl" {
  description = "Command to configure kubectl"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}
