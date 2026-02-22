variable "cluster_name" {
  type        = string
  description = "Name prefix for the EKS cluster and all related IAM resources"
}

variable "cluster_version" {
  type        = string
  description = "Kubernetes version for the EKS control plane"
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "Private subnets for the control plane and node group (no direct internet exposure)"
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type for managed nodes"
}

variable "desired_nodes" {
  type        = number
  description = "Initial node count; EKS adjusts within min/max"
}

variable "min_nodes" {
  type        = number
  description = "Minimum nodes the auto-scaler will not go below"
}

variable "max_nodes" {
  type        = number
  description = "Maximum nodes the auto-scaler can scale up to"
}

variable "admin_user_arn" {
  type        = string
  description = "IAM user ARN granted cluster-admin (Terraform operator)"
}

variable "cicd_role_arn" {
  type        = string
  description = "IAM role ARN for the CI/CD pipeline (Jenkins)"
}

variable "secrets_manager_prefix" {
  type        = string
  description = "Secrets Manager path prefix ESO is allowed to read (e.g. 'smartcart/')"
}
