# For kubectl configuration
output "cluster_name" {
  value = aws_eks_cluster.main.name
}

# For IRSA policies (ALB controller, autoscaler)
output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.eks.arn
}

# For External Secrets Operator IRSA
output "eso_role_arn" {
  value = aws_iam_role.eso.arn
}

# For ArgoCD Image Updater IRSA
output "argocd_image_updater_role_arn" {
  value = aws_iam_role.argocd_image_updater.arn
}
