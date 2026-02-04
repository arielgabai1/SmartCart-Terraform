# Run this to configure kubectl
output "configure_kubectl" {
  value = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.compute.cluster_name}"
}