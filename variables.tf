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
variable "argocd_domain" {
  type = string
}

# GitOps
variable "gitops_repo_url" {
  type = string
}

variable "gitops_username" {
  type = string
}

variable "secrets_manager_prefix" {
  type = string
}

# CDN
variable "frontend_domain" {
  type = string
}

variable "api_origin_domain" {
  type = string
}

# Cloudflare
variable "cloudflare_api_token" {
  type      = string
  sensitive = true
}

variable "cloudflare_zone_id" {
  type = string
}

