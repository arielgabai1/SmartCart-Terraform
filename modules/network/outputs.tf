# For future ALB/ingress setup
output "vpc_id" {
  value = aws_vpc.main.id
}

# For EKS node group
output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}
