locals {
  # Strip scheme so OIDC condition keys match AWS's expected format
  oidc_issuer = replace(aws_eks_cluster.main.identity[0].oidc[0].issuer, "https://", "")

  # Required policies for managed nodes to join, pull images, and allow SSM access
  base_node_policies = [
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
  ]

  # Addons iterated by aws_eks_addon.main; ebs-csi needs IRSA, vpc-cni gets network policy enabled
  eks_addons = {
    ebs-csi = {
      name     = "aws-ebs-csi-driver"
      version  = "v1.55.0-eksbuild.2"
      role_arn = aws_iam_role.ebs_csi_driver.arn
      config   = null
    }
    metrics-server = {
      name     = "metrics-server"
      version  = "v0.8.1-eksbuild.1"
      role_arn = null
      config   = null
    }
    vpc-cni = {
      name     = "vpc-cni"
      version  = "v1.21.1-eksbuild.1"
      role_arn = null
      config   = jsonencode({ enableNetworkPolicy = "true" })
    }
  }

  # Principals granted cluster-admin
  access_entries = {
    admin = var.admin_user_arn
    cicd  = var.cicd_role_arn
  }
}

data "aws_region" "current" {}

data "tls_certificate" "eks" {
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

# Cluster IAM

resource "aws_iam_role" "eks_cluster" {
  name = "${var.cluster_name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks_cluster.name
}

# EKS Cluster

resource "aws_eks_cluster" "main" {
  name     = var.cluster_name
  version  = var.cluster_version
  role_arn = aws_iam_role.eks_cluster.arn

  vpc_config {
    subnet_ids = var.private_subnet_ids
    # Public access kept for kubectl from dev machines; private access for in-cluster traffic
    endpoint_private_access = true
    endpoint_public_access  = true
  }

  # API_AND_CONFIG_MAP allows both aws_eks_access_entry and legacy aws-auth ConfigMap
  access_config {
    authentication_mode = "API_AND_CONFIG_MAP"
  }

  depends_on = [aws_iam_role_policy_attachment.eks_cluster_policy]
}

# OIDC Provider

resource "aws_iam_openid_connect_provider" "eks" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks.certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

# Cluster Access

# Iterates local.access_entries (admin + optional cicd) and grants each cluster-admin
resource "aws_eks_access_entry" "main" {
  for_each      = local.access_entries
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = each.value
}

resource "aws_eks_access_policy_association" "main" {
  for_each      = local.access_entries
  cluster_name  = aws_eks_cluster.main.name
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  principal_arn = aws_eks_access_entry.main[each.key].principal_arn

  access_scope {
    type = "cluster"
  }
}

# Node IAM

resource "aws_iam_role" "eks_nodes" {
  name = "${var.cluster_name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

# Attach all three required managed policies from local.base_node_policies
resource "aws_iam_role_policy_attachment" "eks_nodes" {
  for_each   = toset(local.base_node_policies)
  policy_arn = each.value
  role       = aws_iam_role.eks_nodes.name
}

# Node Group

resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-nodes"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  # Nodes in private subnets; internet access via NAT
  subnet_ids     = var.private_subnet_ids
  instance_types = [var.instance_type]

  scaling_config {
    desired_size = var.desired_nodes
    min_size     = var.min_nodes
    max_size     = var.max_nodes
  }

  # Rolling updates replace one node at a time to maintain availability
  update_config {
    max_unavailable = 1
  }

  depends_on = [aws_iam_role_policy_attachment.eks_nodes]
}

# EBS CSI IRSA

resource "aws_iam_role" "ebs_csi_driver" {
  name = "${var.cluster_name}-ebs-csi-driver-role"

  # Trust policy scoped to the ebs-csi-controller service account in kube-system
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.eks.arn
      }
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ebs_csi_driver" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
  role       = aws_iam_role.ebs_csi_driver.name
}

# Addons

# Iterates local.eks_addons; each entry may carry an IRSA role and custom config
resource "aws_eks_addon" "main" {
  for_each = local.eks_addons

  cluster_name             = aws_eks_cluster.main.name
  addon_name               = each.value.name
  addon_version            = each.value.version
  service_account_role_arn = each.value.role_arn
  configuration_values     = each.value.config

  # OVERWRITE on create to avoid conflicts with pre-existing resources; PRESERVE on update to respect manual tuning
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  depends_on = [aws_eks_node_group.main]
}

# ESO IRSA

resource "aws_iam_policy" "eso" {
  name = "${var.cluster_name}-eso-policy"

  # Scoped to the configured prefix so ESO cannot read unrelated secrets
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret",
      ]
      Resource = "arn:aws:secretsmanager:${data.aws_region.current.id}:*:secret:${var.secrets_manager_prefix}*"
    }]
  })
}

resource "aws_iam_role" "eso" {
  name = "${var.cluster_name}-eso-role"

  # Trust policy scoped to the external-secrets service account in the external-secrets namespace
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.eks.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:external-secrets:external-secrets"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eso" {
  role       = aws_iam_role.eso.name
  policy_arn = aws_iam_policy.eso.arn
}
