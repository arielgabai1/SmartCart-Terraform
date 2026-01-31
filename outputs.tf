output "cluster_name" {
  value = module.compute.cluster_name
}

# Run this to configure kubectl
output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}

# Needed for IRSA
output "oidc_provider_arn" {
  value = module.compute.oidc_provider_arn
}

# For External Secrets Operator IRSA
output "eso_role_arn" {
  value = module.compute.eso_role_arn
}

# For ArgoCD Image Updater IRSA
output "argocd_image_updater_role_arn" {
  value = module.compute.argocd_image_updater_role_arn
}
