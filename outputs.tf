output "vpc_id" {
  value = module.network.vpc_id
}

# Run this to configure kubectl
output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}

# Get the auto-generated ArgoCD admin password
output "argocd_password" {
  value = "argocd admin initial-password -n argocd"
}

# Get the Kibana password for logging access
output "kibana_password" {
  value = "kubectl get secret -n logging logs-es-elastic-user -o jsonpath='{.data.elastic}' | base64 -d && echo"
}

output "s3_files_upload_command" {
  value = "aws s3 sync SmartCart/frontend/static/ s3://smartcart-frontend/"
}