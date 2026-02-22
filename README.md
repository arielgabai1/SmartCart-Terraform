# SmartCart EKS Infrastructure

Terraform configuration for deploying a production EKS cluster on AWS with CDN, GitOps automation, and secrets management.

## Architecture

![Full Flow -- end-to-end system architecture](Diagrams/Full-Flow.png)

### AWS Infrastructure

![AWS Infrastructure](Diagrams/AWS.png)

## Components

- **EKS cluster** with managed node group and Karpenter-ready IAM (roles, instance profile, SQS queue, EventBridge rules)
- **CloudFront CDN** with S3 origin for static files and `/api/*` passthrough to K8s ingress
- **ACM certificate** (us-east-1) with Cloudflare DNS validation
- **Cloudflare DNS** records (frontend CNAME, ACM validation CNAME)
- **ArgoCD** (Helm) with ingress and repo credentials via ExternalSecret
- **External Secrets Operator** (Helm) + ClusterSecretStore backed by AWS Secrets Manager
- **EBS CSI Driver** (EKS addon, IRSA)
- **Metrics Server** (EKS addon, HPA support)

## Prerequisites

- Terraform >= 1.0
- AWS CLI configured with appropriate permissions
- S3 bucket for remote state backend (native S3 locking via `use_lockfile`)
- AWS Secrets Manager secret containing GitOps repo credentials (e.g. `gitlab_token`)
- Cloudflare API token with DNS edit permissions + zone ID

## Providers

| Provider   | Source               | Version   |
|------------|----------------------|-----------|
| AWS        | hashicorp/aws        | ~> 6.0    |
| Cloudflare | cloudflare/cloudflare| ~> 5.0    |
| Helm       | hashicorp/helm       | ~> 3.0    |
| kubectl    | gavinbunney/kubectl  | ~> 1.19.0 |
| time       | hashicorp/time       | 0.13.1    |

## Usage

```bash
cd SmartCart-Terraform/envs/prod

# Copy and edit configuration
cp ../../terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

terraform init
terraform plan
terraform apply

# Configure kubectl (printed as output)
aws eks update-kubeconfig --region <region> --name <project>-eks

# Verify ArgoCD applications
kubectl get applications -n argocd
```

### Adding a New Environment

```bash
cp -r envs/prod envs/dev
```

Edit `envs/dev/terraform.tfvars` with environment-specific values (smaller instances, fewer nodes, different domains). Edit `envs/dev/providers.tf` backend key to use a separate state file (e.g. `smartcart/dev/terraform.tfstate`).

```bash
cd envs/dev && terraform init && terraform apply
```

## Configuration

See `terraform.tfvars.example` for a full template.

| Group      | Variable                 | Description                                  |
|------------|--------------------------|----------------------------------------------|
| General    | `aws_region`             | AWS region for all resources                 |
| General    | `project_name`           | Project name used in resource naming         |
| Network    | `vpc_cidr`               | VPC CIDR block                               |
| Network    | `az_count`               | Number of availability zones                 |
| EKS        | `eks_version`            | Kubernetes version                           |
| EKS        | `instance_type`          | EC2 instance type for node group             |
| EKS        | `desired_nodes`          | Desired node count                           |
| EKS        | `min_nodes`              | Minimum node count                           |
| EKS        | `max_nodes`              | Maximum node count                           |
| EKS        | `admin_user_arn`         | IAM user ARN for cluster admin access        |
| EKS        | `cicd_role_arn`          | IAM role ARN for CI/CD cluster access        |
| ArgoCD     | `argocd_domain`          | Domain for ArgoCD ingress                    |
| GitOps     | `gitops_repo_url`        | GitOps repository URL                        |
| GitOps     | `gitops_username`        | GitOps repository username                   |
| GitOps     | `secrets_manager_prefix` | AWS Secrets Manager key prefix               |
| CDN        | `frontend_domain`        | Domain for CloudFront distribution           |
| CDN        | `api_origin_domain`      | Domain for API origin (K8s ingress)          |
| Cloudflare | `cloudflare_api_token`   | Cloudflare API token (sensitive)             |
| Cloudflare | `cloudflare_zone_id`     | Cloudflare zone ID                           |

## Project Structure

```
├── modules/
│   ├── network/              # VPC, subnets, NAT gateway, route tables
│   ├── eks/                  # EKS cluster, node group, IAM, OIDC, addons, ESO IRSA
│   ├── karpenter/            # Karpenter IAM, SQS, EventBridge rules
│   ├── cdn/                  # ACM cert, DNS, S3 bucket, CloudFront, OAC
│   └── gitops/               # ESO + ArgoCD Helm releases, Applications
├── envs/
│   └── prod/
│       ├── main.tf           # Module composition
│       ├── variables.tf      # Input variables
│       ├── outputs.tf        # Outputs (kubectl config, passwords, S3 upload)
│       ├── providers.tf      # Provider config + S3 backend
│       └── terraform.tfvars  # Production values
├── terraform.tfvars.example  # Example variable values
├── destroy.sh                # Pre-destroy cleanup script
├── Diagrams/                 # Architecture diagrams
└── README.md
```

## Outputs

| Output                   | Description                                      |
|--------------------------|--------------------------------------------------|
| `configure_kubectl`      | `aws eks update-kubeconfig` command to run        |
| `argocd_password`        | Command to retrieve ArgoCD initial admin password |
| `kibana_password`        | Command to retrieve Kibana elastic password       |
| `s3_files_upload_command` | `aws s3 sync` command to upload frontend files   |

## Cleanup

Run the destroy script from the environment directory:

```bash
cd envs/prod
../../destroy.sh
```

The script runs in phases:

1. **Resource cleanup** - Deletes K8s-created AWS resources that Terraform doesn't manage: load balancers, target groups, NAT gateways, EIPs, ENIs, security groups, and Karpenter-provisioned EC2 instances
2. **K8s resource destroy** - Targeted `terraform destroy` of Helm releases and kubectl manifests while the cluster is still running
3. **Infrastructure destroy** - Full `terraform destroy` of all remaining resources (cluster, network, CDN, DNS)
4. **EBS cleanup** - Removes orphaned EBS volumes tagged with the cluster name
