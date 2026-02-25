variable "eso_role_arn" {
  type        = string
  description = "IAM role ARN for the External Secrets Operator service account (IRSA)"
}

variable "aws_region" {
  type        = string
  description = "AWS region used by the ClusterSecretStore to reach Secrets Manager"
}

variable "argocd_domain" {
  type        = string
  description = "Hostname for the ArgoCD ingress, managed by External-DNS"
}

variable "gitops_repo_url" {
  type        = string
  description = "Git repository URL ArgoCD watches for manifests"
}

variable "gitops_username" {
  type        = string
  description = "Git username embedded in the ArgoCD repo Secret (token auth)"
}

variable "secrets_manager_prefix" {
  type        = string
  description = "Secrets Manager secret name/path that contains the gitlab_token property"
}

variable "eso_chart_version" {
  type        = string
  default     = "1.3.2"
  description = "Helm chart version for External Secrets Operator"
}

variable "argocd_chart_version" {
  type        = string
  default     = "9.4.1"
  description = "Helm chart version for Argo CD"
}
