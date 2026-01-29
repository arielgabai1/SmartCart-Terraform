# General
variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "project_name" {
  description = "Project name for tagging"
  type        = string
}

# Network
variable "network_config" {
  description = "Network configuration"
  type = object({
    vpc_cidr = string
    az_count = number
  })
}

# EKS
variable "eks_config" {
  description = "EKS Cluster configuration"
  type = object({
    cluster_name  = string
    version       = string
    instance_type = string
    scaling = object({
      desired = number
      min     = number
      max     = number
    })
  })
}
