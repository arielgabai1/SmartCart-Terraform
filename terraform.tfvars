# --- General ---
aws_region   = "ap-south-1"
project_name = "smartcart"

# --- Network ---
network_config = {
  vpc_cidr = "10.0.0.0/16"
  az_count = 2
}

# --- EKS ---
eks_config = {
  cluster_name  = "smartcart-eks"
  version       = "1.34"
  instance_type = "t3a.medium"
  scaling = {
    desired = 2
    min     = 2
    max     = 3
  }
}
