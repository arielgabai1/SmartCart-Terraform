# SmartCart EKS Infrastructure

Terraform configuration for deploying an EKS cluster on AWS with ArgoCD GitOps automation.

## Architecture

```
                              VPC (10.0.0.0/16)
                                     |
                            Internet Gateway
                                     |
              +-----------------------+-----------------------+
              |                                               |
       Public Subnet (AZ-1)                        Public Subnet (AZ-N)
              |
         NAT Gateway
              |
              +-------------------+-------------------+
              |                   |                   |
      Private Subnet (AZ-1)  ... Private Subnet   EKS Control Plane
                                   (AZ-N)            (Managed)
              |                   |
          EKS Nodes           EKS Nodes
```

Components deployed on the cluster:
- **External Secrets Operator** - syncs secrets from AWS Secrets Manager
- **ArgoCD** - GitOps continuous delivery
- **EBS CSI Driver** - persistent volume support

## Usage

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

terraform init
terraform plan -out=tfplan
terraform apply tfplan

# Configure kubectl (printed as output)
aws eks update-kubeconfig --region <region> --name <project>-eks

# Verify
kubectl get applications -n argocd
```

After apply, ArgoCD is installed and bootstraps two Application CRs that sync from your GitOps repo.

## Configuration

Edit `terraform.tfvars`:

```hcl
# General
aws_region   = "ap-south-1"
project_name = "smartcart"

# Network
vpc_cidr = "10.0.0.0/16"
az_count = 3

# EKS
eks_version    = "1.35"
instance_type  = "t3a.medium"
desired_nodes  = 3
min_nodes      = 3
max_nodes      = 3
admin_user_arn = "arn:aws:iam::ACCOUNT:user/USERNAME"
cicd_role_arn  = "arn:aws:iam::ACCOUNT:role/ROLE"  # optional

# GitOps
gitops_repo_url        = "https://gitlab.com/user/gitops-repo.git"
gitops_username        = "username"
secrets_manager_prefix = "smartcart/secrets"
```

## Structure

```
├── main.tf          # Module composition, locals
├── argocd.tf        # ESO, ClusterSecretStore, ArgoCD, GitOps Applications
├── variables.tf     # Input variables
├── outputs.tf       # kubectl configuration command
├── providers.tf     # AWS, Helm, kubectl, time providers + S3 backend
├── destroy.sh       # Pre-destroy cleanup script for orphaned AWS resources
└── modules/
    ├── network/     # VPC, subnets, NAT, route tables
    └── compute/     # EKS cluster, node group, IAM roles, IRSA, EBS CSI
```

## Cleanup

Use the destroy script to clean up Kubernetes-created AWS resources (load balancers, ENIs, EIPs) before destroying infrastructure:

```bash
./destroy.sh
```
