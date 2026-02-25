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

variable "access_entries" {
  type = map(object({
    principal_arn     = string
    policy_arn        = string
    access_scope_type = string
    namespaces        = optional(list(string), [])
  }))
  description = "Map of cluster access entries; each key is a logical name, value defines the IAM principal, policy ARN, scope type, and optional namespace list"
}

variable "addon_versions" {
  type = map(string)
  default = {
    ebs-csi        = "v1.55.0-eksbuild.2"
    metrics-server = "v0.8.1-eksbuild.1"
    vpc-cni        = "v1.21.1-eksbuild.1"
  }
  description = "Version strings for EKS managed addons, keyed by addon short name"
}

variable "secrets_manager_prefix" {
  type        = string
  description = "Secrets Manager path prefix ESO is allowed to read (e.g. 'smartcart/')"
}
