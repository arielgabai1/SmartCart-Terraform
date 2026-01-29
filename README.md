# SmartCart EKS Infrastructure

Terraform configuration for deploying an EKS cluster on AWS.

## Architecture

```
                              VPC (10.0.0.0/16)
                                     │
                            Internet Gateway
                                     │
              ┌──────────────────────┴──────────────────────┐
              │                                             │
       Public Subnet (AZ-1)                        Public Subnet (AZ-2)
        10.0.0.0/24                                  10.0.1.0/24
              │
         NAT Gateway
              │
              ├──────────────────────┬──────────────────────┤
              │                      │                      │
      Private Subnet (AZ-1)   Private Subnet (AZ-2)   EKS Control Plane
        10.0.10.0/24            10.0.11.0/24             (Managed)
              │                      │
          EKS Node               EKS Node
```

## Usage

```bash
terraform init
terraform apply

# Configure kubectl
aws eks update-kubeconfig --region ap-south-1 --name smartcart-eks
```

## Configuration

Edit `terraform.tfvars` to customize:

```hcl
aws_region     = "ap-south-1"
project_name   = "smartcart"
vpc_cidr       = "10.0.0.0/16"
az_count       = 2
eks_version    = "1.35"
instance_type  = "t3a.medium"
desired_nodes  = 2
min_nodes      = 2
max_nodes      = 3
admin_user_arn = "arn:aws:iam::ACCOUNT:user/USERNAME"
```

## Structure

```
├── main.tf          # Module composition
├── variables.tf     # Input variables
├── outputs.tf       # Outputs
├── providers.tf     # Provider config
├── terraform.tfvars # Values
└── modules/
    ├── network/     # VPC, subnets, NAT
    └── compute/     # EKS, nodes, IAM
```

## Cleanup

```bash
terraform destroy
```
