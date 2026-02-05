# Run this to configure kubectl
output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}

# Upload frontend files to S3 (run after apply, before first use)
output "deploy_frontend" {
  value = "aws s3 sync SmartCart/frontend/static/ s3://${module.cdn.s3_bucket_name}/ --delete --region ${var.aws_region}"
}

# Get the auto-generated ArgoCD admin password
output "argocd_password" {
  value = "argocd admin initial-password -n argocd"
}

# Get the Kibana password for logging access
output "kibana_password" {
  value = "Portfolio % kubectl get secret -n logging logs-es-elastic-user -o jsonpath='{.data.elastic}' | base64 -d && echo"
}