variable "cluster_name" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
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
  default = ""
}

variable "region" {
  type = string
}

variable "secrets_manager_prefix" {
  type = string
}
