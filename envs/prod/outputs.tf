output "configure_kubectl" {
  description = "Run this after apply to configure local kubectl access"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "argocd_password" {
  description = "Retrieve the initial ArgoCD admin password"
  value       = "argocd admin initial-password -n argocd"
}

output "kibana_password" {
  description = "Retrieve the Elasticsearch/Kibana elastic user password"
  value       = "kubectl get secret -n logging logs-es-elastic-user -o jsonpath='{.data.elastic}' | base64 -d && echo"
}

output "s3_files_upload_command" {
  description = "Sync frontend static files to the S3 bucket after first apply"
  value       = "aws s3 sync SmartCart/static/ s3://${module.cdn.s3_bucket_name}/"
}
