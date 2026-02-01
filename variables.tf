# General
variable "aws_region" {
  type = string
}

variable "project_name" {
  type = string
}

# Network
variable "vpc_cidr" {
  type = string
}

variable "az_count" {
  type = number
}

# EKS
variable "eks_version" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "desired_nodes" {
  type = number
}

variable "min_nodes" {
  type = number
}

variable "max_nodes" {
  type = number
}

variable "admin_user_arn" {
  type = string
}

variable "cicd_role_arn" {
  type    = string
}

# ArgoCD
variable "gitlab_token" {
  type      = string
  sensitive = true
}
