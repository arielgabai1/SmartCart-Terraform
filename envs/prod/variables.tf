# General
variable "aws_region" {
  type        = string
  description = "Primary AWS region for all resources"
}

variable "project_name" {
  type        = string
  description = "Used as a name prefix across all resources and tags"
}

# Network
variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
}

variable "az_count" {
  type        = number
  description = "Number of AZs to spread subnets across for high availability"
}

# EKS
variable "eks_version" {
  type        = string
  description = "Kubernetes version for the EKS control plane"
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type for the managed node group (baseline capacity before Karpenter scales)"
}

variable "desired_nodes" {
  type        = number
  description = "Initial node count; Karpenter takes over dynamic scaling after bootstrap"
}

variable "min_nodes" {
  type        = number
  description = "Minimum nodes kept running to ensure cluster availability"
}

variable "max_nodes" {
  type        = number
  description = "Hard ceiling on node group size"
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

# GitOps
variable "argocd_domain" {
  type        = string
  description = "Hostname for the ArgoCD UI ingress"
}

variable "gitops_repo_url" {
  type        = string
  description = "Git repository ArgoCD watches for Helm chart changes"
}

variable "gitops_username" {
  type        = string
  description = "Git username for ArgoCD repo credentials"
}

variable "secrets_manager_prefix" {
  type        = string
  description = "Prefix path in AWS Secrets Manager; ESO fetches secrets under this path"
}

# CDN
variable "frontend_domain" {
  type        = string
  description = "Public domain served by CloudFront (e.g. arielgabai.com)"
}

variable "api_origin_domain" {
  type        = string
  description = "Origin domain for /api/* requests routed through CloudFront to the K8s ingress"
}

# Cloudflare
variable "cloudflare_api_token" {
  type        = string
  sensitive   = true
  description = "Cloudflare API token with DNS edit permissions for the zone"
}

variable "cloudflare_zone_id" {
  type        = string
  description = "Cloudflare zone ID for the domain managed by this project"
}
