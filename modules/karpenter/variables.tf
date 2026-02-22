variable "cluster_name" {
  type        = string
  description = "EKS cluster name, used to scope IAM roles and tag resources"
}

variable "cluster_arn" {
  type        = string
  description = "Full cluster ARN, used to restrict eks:DescribeCluster to this cluster only"
}

variable "oidc_provider_arn" {
  type        = string
  description = "OIDC provider ARN for IRSA trust policy on the controller role"
}

variable "oidc_issuer" {
  type        = string
  description = "OIDC issuer URL (without https://) used as the condition key prefix in assume-role policy"
}

variable "cluster_security_group_id" {
  type        = string
  description = "Cluster SG to tag for Karpenter node discovery"
}
