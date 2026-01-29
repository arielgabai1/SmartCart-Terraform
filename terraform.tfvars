# General
aws_region   = "ap-south-1"
project_name = "smartcart"

# Network
vpc_cidr = "10.0.0.0/16"
az_count = 2

# EKS
eks_version    = "1.35"
instance_type  = "t3a.medium"
desired_nodes  = 2
min_nodes      = 2
max_nodes      = 3
admin_user_arn = "arn:aws:iam::043187663485:user/student-Ariel.Gabay"
