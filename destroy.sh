#!/bin/bash
set -euo pipefail

REGION="ap-south-1"
CLUSTER_NAME="smartcart-eks"

VPC_ID=$(terraform output -raw vpc_id 2>/dev/null || terraform show -json 2>/dev/null | grep -o 'vpc-[a-z0-9]*' | head -1 || echo "")

if [ -z "$VPC_ID" ]; then
  echo "Warning: Could not determine VPC_ID, skipping resource cleanup"
  terraform destroy -auto-approve -target=module.compute -target=module.network
  exit 0
fi

echo "Cleaning up resources in VPC: $VPC_ID"

# Delete ALB/NLB load balancers tagged with cluster (in VPC)
echo "Deleting ALB/NLB load balancers..."
for arn in $(aws elbv2 describe-load-balancers --region $REGION --query "LoadBalancers[?VpcId=='$VPC_ID'].LoadBalancerArn" --output text 2>/dev/null || echo ""); do
  [ -z "$arn" ] && continue
  # Only delete if tagged with our cluster
  has_tag=$(aws elbv2 describe-tags --resource-arns "$arn" --region $REGION \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='elbv2.k8s.aws/cluster']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $arn"
    aws elbv2 delete-load-balancer --load-balancer-arn "$arn" --region $REGION || true
  fi
done

# Delete classic ELBs tagged with cluster (in VPC)
echo "Deleting classic ELBs..."
for elb in $(aws elb describe-load-balancers --region $REGION --query "LoadBalancerDescriptions[?VPCId=='$VPC_ID'].LoadBalancerName" --output text 2>/dev/null || echo ""); do
  [ -z "$elb" ] && continue
  # Only delete if tagged with our cluster
  has_tag=$(aws elb describe-tags --load-balancer-names "$elb" --region $REGION \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $elb"
    aws elb delete-load-balancer --load-balancer-name "$elb" --region $REGION || true
  fi
done

# Delete target groups tagged with cluster (in VPC)
echo "Deleting target groups..."
for tg in $(aws elbv2 describe-target-groups --region $REGION --query "TargetGroups[?VpcId=='$VPC_ID'].TargetGroupArn" --output text 2>/dev/null || echo ""); do
  [ -z "$tg" ] && continue
  # Only delete if tagged with our cluster
  has_tag=$(aws elbv2 describe-tags --resource-arns "$tg" --region $REGION \
    --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='elbv2.k8s.aws/cluster']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $tg"
    aws elbv2 delete-target-group --target-group-arn "$tg" --region $REGION || true
  fi
done

# Wait for LB ENIs to be released
echo "Waiting for load balancer cleanup..."
sleep 60

# Capture NAT Gateway EIP allocation IDs before deletion
echo "Capturing NAT Gateway EIPs..."
NAT_EIP_ALLOCS=$(aws ec2 describe-nat-gateways --region $REGION \
  --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available,pending" \
  --query 'NatGateways[].NatGatewayAddresses[].AllocationId' --output text 2>/dev/null || echo "")

# Delete NAT Gateways
echo "Deleting NAT Gateways..."
for nat in $(aws ec2 describe-nat-gateways --region $REGION --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available,pending" --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo ""); do
  [ -z "$nat" ] && continue
  echo "  Deleting: $nat"
  aws ec2 delete-nat-gateway --nat-gateway-id "$nat" --region $REGION || true
done

# Wait for NAT gateway deletion
echo "Waiting for NAT gateway deletion..."
for nat in $(aws ec2 describe-nat-gateways --region $REGION --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=deleting" --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo ""); do
  [ -z "$nat" ] && continue
  echo "  Waiting for $nat to delete..."
  aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$nat" --region $REGION 2>/dev/null || sleep 60
done

# Release NAT Gateway EIPs (captured before deletion)
echo "Releasing NAT Gateway EIPs..."
for alloc in $NAT_EIP_ALLOCS; do
  [ -z "$alloc" ] && continue
  echo "  Releasing: $alloc"
  aws ec2 release-address --allocation-id "$alloc" --region $REGION || true
done

# Release Elastic IPs tagged with cluster
echo "Releasing tagged Elastic IPs..."
for alloc in $(aws ec2 describe-addresses --region $REGION --query "Addresses[?Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME']].AllocationId" --output text 2>/dev/null || echo ""); do
  [ -z "$alloc" ] && continue
  echo "  Releasing: $alloc"
  aws ec2 release-address --allocation-id "$alloc" --region $REGION || true
done

# Delete ENIs created by EKS/Kubernetes (retry loop for attached ENIs)
echo "Deleting ENIs..."
for attempt in 1 2 3; do
  remaining=0
  for eni in $(aws ec2 describe-network-interfaces --region $REGION --filters "Name=vpc-id,Values=$VPC_ID" --query 'NetworkInterfaces[?Status==`available`].NetworkInterfaceId' --output text 2>/dev/null || echo ""); do
    [ -z "$eni" ] && continue
    # Only delete if tagged with our cluster or is EKS-managed
    has_tag=$(aws ec2 describe-tags --region $REGION --filters "Name=resource-id,Values=$eni" \
      --query "Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='aws:eks:cluster-name' || starts_with(Key, 'eks:')]" --output text 2>/dev/null || echo "")
    # Also check ENI description for EKS patterns
    desc=$(aws ec2 describe-network-interfaces --region $REGION --network-interface-ids "$eni" \
      --query 'NetworkInterfaces[0].Description' --output text 2>/dev/null || echo "")
    if [ -n "$has_tag" ] || [[ "$desc" == *"EKS"* ]] || [[ "$desc" == *"eks"* ]] || [[ "$desc" == *"$CLUSTER_NAME"* ]]; then
      echo "  Deleting: $eni"
      aws ec2 delete-network-interface --network-interface-id "$eni" --region $REGION || remaining=$((remaining + 1))
    fi
  done
  [ $remaining -eq 0 ] && break
  echo "  Retry $attempt: $remaining ENIs remaining, waiting..."
  sleep 30
done

# Delete security groups tagged with cluster (except default)
echo "Deleting security groups..."
for sg in $(aws ec2 describe-security-groups --region $REGION --filters "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text 2>/dev/null || echo ""); do
  [ -z "$sg" ] && continue
  # Only delete if tagged with our cluster or created by EKS
  has_tag=$(aws ec2 describe-tags --region $REGION --filters "Name=resource-id,Values=$sg" \
    --query "Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME' || Key=='aws:eks:cluster-name']" --output text 2>/dev/null || echo "")
  if [ -n "$has_tag" ]; then
    echo "  Deleting: $sg"
    aws ec2 delete-security-group --group-id "$sg" --region $REGION || true
  fi
done

# Terminate Karpenter-provisioned EC2 instances (not managed by Terraform)
echo "Terminating Karpenter nodes..."
KARPENTER_INSTANCES=$(aws ec2 describe-instances --region $REGION --filters \
  "Name=tag:karpenter.sh/nodepool,Values=*" \
  "Name=tag:kubernetes.io/cluster/$CLUSTER_NAME,Values=owned" \
  "Name=instance-state-name,Values=running,pending" \
  --query 'Reservations[].Instances[].InstanceId' --output text 2>/dev/null || echo "")
if [ -n "$KARPENTER_INSTANCES" ]; then
  echo "  Terminating: $KARPENTER_INSTANCES"
  aws ec2 terminate-instances --instance-ids $KARPENTER_INSTANCES --region $REGION || true
  echo "  Waiting for termination..."
  aws ec2 wait instance-terminated --instance-ids $KARPENTER_INSTANCES --region $REGION 2>/dev/null || sleep 30
fi

# Phase 1: destroy K8s resources while cluster is still alive
echo "Phase 1: Destroying K8s resources (cluster still up)..."
terraform destroy -auto-approve \
  -target=kubectl_manifest.argocd_apps \
  -target=kubectl_manifest.argocd_infrastructure \
  -target=time_sleep.wait_for_secret_sync \
  -target=kubectl_manifest.argocd_repo_secret \
  -target=kubectl_manifest.cluster_secret_store \
  -target=helm_release.argocd \
  -target=helm_release.external_secrets \
  || echo "Warning: some K8s resources failed to destroy, continuing..."

# Phase 2: destroy cluster and network
echo "Phase 2: Destroying cluster and network..."
terraform destroy -auto-approve \
  -target=module.compute \
  -target=module.network

# Delete orphaned EBS volumes after cluster is gone
echo "Cleaning up orphaned EBS volumes..."
for vol in $(aws ec2 describe-volumes --region $REGION --filters \
  "Name=tag-key,Values=kubernetes.io/cluster/$CLUSTER_NAME" \
  "Name=status,Values=available" \
  --query 'Volumes[].VolumeId' --output text 2>/dev/null || echo ""); do
  [ -z "$vol" ] && continue
  echo "  Deleting: $vol"
  aws ec2 delete-volume --volume-id "$vol" --region $REGION || true
done

# Also check for volumes created by EBS CSI driver
for vol in $(aws ec2 describe-volumes --region $REGION --filters \
  "Name=tag:kubernetes.io/created-for/pvc/namespace,Values=*" \
  "Name=status,Values=available" \
  --query 'Volumes[].VolumeId' --output text 2>/dev/null || echo ""); do
  [ -z "$vol" ] && continue
  # Verify it belongs to our cluster
  cluster_tag=$(aws ec2 describe-tags --region $REGION --filters "Name=resource-id,Values=$vol" \
    --query "Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME'].Value" --output text 2>/dev/null || echo "")
  if [ -n "$cluster_tag" ]; then
    echo "  Deleting CSI volume: $vol"
    aws ec2 delete-volume --volume-id "$vol" --region $REGION || true
  fi
done

echo "Cleanup complete."
