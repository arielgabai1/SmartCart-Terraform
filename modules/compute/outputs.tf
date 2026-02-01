# For kubectl configuration
output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.main.endpoint
}

output "cluster_ca_cert" {
  value = aws_eks_cluster.main.certificate_authority[0].data
}

# For IRSA policies (ALB controller, autoscaler)
output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.eks.arn
}

# For External Secrets Operator IRSA
output "eso_role_arn" {
  value = aws_iam_role.eso.arn
}
