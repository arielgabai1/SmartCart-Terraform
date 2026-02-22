variable "cluster_name" {
  type        = string
  description = "EKS cluster name, used to tag subnets for LB controller and Karpenter discovery"
}

variable "vpc_cidr" {
  type        = string
  description = "Base CIDR for the VPC; /8 subnets are carved from this automatically"
}

variable "az_count" {
  type        = number
  description = "Number of AZs to spread public/private subnets across"
}
