output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}

output "argocd_password" {
  value = "argocd admin initial-password -n argocd"
}

output "kibana_password" {
  value = "kubectl get secret -n logging logs-es-elastic-user -o jsonpath='{.data.elastic}' | base64 -d && echo"
}

output "s3_files_upload_command" {
  value = "aws s3 sync SmartCart/frontend/static/ s3://${module.cdn.s3_bucket_name}/"
}
