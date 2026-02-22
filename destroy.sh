#!/bin/bash
set -euo pipefail

REGION=$(aws configure get region 2>/dev/null || echo "ap-south-1")
CLUSTER_NAME=$(terraform -chdir=envs/prod show -json 2>/dev/null | jq -r '
  .values.root_module.child_modules[]
  | select(.address=="module.eks")
  | .resources[]
  | select(.type=="aws_eks_cluster")
  | .values.name' 2>/dev/null || echo "smartcart-eks")

VPC_ID=$(aws ec2 describe-vpcs --region "$REGION" \
  --filters "Name=tag:Project,Values=${CLUSTER_NAME%-eks}" \
  --query 'Vpcs[0].VpcId' --output text 2>/dev/null || echo "")

if [ -z "$VPC_ID" ] || [ "$VPC_ID" = "None" ]; then
  echo "Warning: Could not determine VPC_ID, skipping resource cleanup"
  terraform -chdir=envs/prod destroy -auto-approve
  exit 0
fi

echo "Cleaning up resources in VPC: $VPC_ID"

# --- Pre-cleanup: remove K8s-created resources that Terraform doesn't manage ---

# Delete ALB/NLB load balancers tagged with cluster (in VPC)
echo "Deleting ALB/NLB load balancers..."
for arn in $(aws elbv2 describe-load-balancers --region "$REGION" --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerArn" --output text 2>/dev/null || echo ""); do
  [ -z "$arn" ] && continue
  has_tag=$(aws elbv2 describe-tags --resource-arns "$arn" --region "$REGION" \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='elbv2.k8s.aws/cluster']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $arn"
    aws elbv2 delete-load-balancer --load-balancer-arn "$arn" --region "$REGION" || true
  fi
done

# Delete classic ELBs tagged with cluster (in VPC)
echo "Deleting classic ELBs..."
for elb in $(aws elb describe-load-balancers --region "$REGION" --query "LoadBalancerDescriptions[?VPCId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || echo ""); do
  [ -z "$elb" ] && continue
  has_tag=$(aws elb describe-tags --load-balancer-names "$elb" --region "$REGION" \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $elb"
    aws elb delete-load-balancer --load-balancer-name "$elb" --region "$REGION" || true
  fi
done

# Delete target groups tagged with cluster (in VPC)
echo "Deleting target groups..."
for tg in $(aws elbv2 describe-target-groups --region "$REGION" --query "TargetGroups[?VpcId=='$VPC_ID'].TargetGroupArn" --output text 2>/dev/null || echo ""); do
  [ -z "$tg" ] && continue
  has_tag=$(aws elbv2 describe-tags --resource-arns "$tg" --region "$REGION" \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='elbv2.k8s.aws/cluster']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $tg"
    aws elbv2 delete-target-group --target-group-arn "$tg" --region "$REGION" || true
  fi
done

echo "Waiting for load balancer cleanup..."
sleep 60

# Terminate Karpenter-provisioned EC2 instances (not managed by Terraform)
echo "Terminating Karpenter nodes..."
KARPENTER_INSTANCES=$(aws ec2 describe-instances --region "$REGION" --filters \
  "Name=tag:karpenter.sh/nodepool,Values=*" \
  "Name=tag:kubernetes.io/cluster/$CLUSTER_NAME,Values=owned" \
  "Name=instance-state-name,Values=running,pending" \
  --query 'Reservations[].Instances[].InstanceId' --output text 2>/dev/null || echo "")
if [ -n "$KARPENTER_INSTANCES" ]; then
  echo "  Terminating: $KARPENTER_INSTANCES"
  aws ec2 terminate-instances --instance-ids $KARPENTER_INSTANCES --region "$REGION" || true
  echo "  Waiting for termination..."
  aws ec2 wait instance-terminated --instance-ids $KARPENTER_INSTANCES --region "$REGION" 2>/dev/null || sleep 30
fi

# --- Phase 1: destroy K8s resources while cluster is still alive ---

echo "Phase 1: Destroying K8s resources (cluster still up)..."
terraform -chdir=envs/prod destroy -auto-approve \
  -target=module.gitops.kubectl_manifest.argocd_app_smartcart \
  -target=module.gitops.kubectl_manifest.argocd_app_infrastructure \
  -target=module.gitops.time_sleep.wait_for_secret_sync \
  -target=module.gitops.kubectl_manifest.argocd_repo_secret \
  -target=module.gitops.kubectl_manifest.cluster_secret_store \
  -target=module.gitops.kubectl_manifest.storage_class \
  -target=module.gitops.helm_release.argocd \
  -target=module.gitops.helm_release.external_secrets \
  || echo "Warning: some K8s resources failed to destroy, continuing..."

# --- Phase 2: destroy everything remaining (cluster, network, CDN, DNS) ---

echo "Phase 2: Destroying all remaining infrastructure..."
terraform -chdir=envs/prod destroy -auto-approve

# --- Post-cleanup: remove orphaned resources after cluster is gone ---

# Capture and delete NAT Gateways
echo "Deleting NAT Gateways..."
NAT_EIP_ALLOCS=$(aws ec2 describe-nat-gateways --region "$REGION" \
  --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available,pending" \
  --query 'NatGateways[].NatGatewayAddresses[].AllocationId' --output text 2>/dev/null || echo "")

for nat in $(aws ec2 describe-nat-gateways --region "$REGION" --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available,pending" --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo ""); do
  [ -z "$nat" ] && continue
  echo "  Deleting: $nat"
  aws ec2 delete-nat-gateway --nat-gateway-id "$nat" --region "$REGION" || true
done

echo "Waiting for NAT gateway deletion..."
for nat in $(aws ec2 describe-nat-gateways --region "$REGION" --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=deleting" --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo ""); do
  [ -z "$nat" ] && continue
  aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$nat" --region "$REGION" 2>/dev/null || sleep 60
done

# Release EIPs
echo "Releasing EIPs..."
for alloc in $NAT_EIP_ALLOCS; do
  [ -z "$alloc" ] && continue
  echo "  Releasing: $alloc"
  aws ec2 release-address --allocation-id "$alloc" --region "$REGION" || true
done

for alloc in $(aws ec2 describe-addresses --region "$REGION" --query "Addresses[?Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME']].AllocationId" --output text 2>/dev/null || echo ""); do
  [ -z "$alloc" ] && continue
  echo "  Releasing: $alloc"
  aws ec2 release-address --allocation-id "$alloc" --region "$REGION" || true
done

# Delete orphaned ENIs (now safe — cluster is gone, ENIs are released)
echo "Deleting orphaned ENIs..."
for attempt in 1 2 3; do
  remaining=0
  for eni in $(aws ec2 describe-network-interfaces --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query 'NetworkInterfaces[?Status==`available`].NetworkInterfaceId' --output text 2>/dev/null || echo ""); do
    [ -z "$eni" ] && continue
    echo "  Deleting: $eni"
    aws ec2 delete-network-interface --network-interface-id "$eni" --region "$REGION" || remaining=$((remaining + 1))
  done
  [ $remaining -eq 0 ] && break
  echo "  Retry $attempt: $remaining ENIs remaining, waiting..."
  sleep 30
done

# Delete orphaned security groups (now safe — no ENI dependencies)
echo "Deleting orphaned security groups..."
CLUSTER_SGS=""
for sg in $(aws ec2 describe-security-groups --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text 2>/dev/null || echo ""); do
  [ -z "$sg" ] && continue
  CLUSTER_SGS="$CLUSTER_SGS $sg"
done

for sg in $CLUSTER_SGS; do
  for rule in $(aws ec2 describe-security-group-rules --region "$REGION" \
    --filters "Name=group-id,Values=$sg" --query 'SecurityGroupRules[?ReferencedGroupInfo!=null].SecurityGroupRuleId' --output text 2>/dev/null || echo ""); do
    [ -z "$rule" ] && continue
    aws ec2 revoke-security-group-ingress --region "$REGION" --group-id "$sg" --security-group-rule-ids "$rule" 2>/dev/null || \
    aws ec2 revoke-security-group-egress --region "$REGION" --group-id "$sg" --security-group-rule-ids "$rule" 2>/dev/null || true
  done
done

for sg in $CLUSTER_SGS; do
  echo "  Deleting: $sg"
  aws ec2 delete-security-group --group-id "$sg" --region "$REGION" || true
done

# Delete orphaned EBS volumes
echo "Cleaning up orphaned EBS volumes..."
for vol in $(aws ec2 describe-volumes --region "$REGION" --filters \
  "Name=tag-key,Values=kubernetes.io/cluster/$CLUSTER_NAME" \
  "Name=status,Values=available" \
  --query 'Volumes[].VolumeId' --output text 2>/dev/null || echo ""); do
  [ -z "$vol" ] && continue
  echo "  Deleting: $vol"
  aws ec2 delete-volume --volume-id "$vol" --region "$REGION" || true
done

echo "Cleanup complete."
