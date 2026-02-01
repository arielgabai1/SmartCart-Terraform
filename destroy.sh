#!/bin/bash
set -euo pipefail

REGION="ap-south-1"
CLUSTER_NAME="smartcart-eks"

VPC_ID=$(terraform output -raw vpc_id 2>/dev/null || terraform show -json 2>/dev/null | grep -o 'vpc-[a-z0-9]*' | head -1 || echo "")

# Delete all ELBs tagged with cluster
for elb in $(aws elb describe-load-balancers --region $REGION --output text --query 'LoadBalancerDescriptions[].LoadBalancerName' 2>/dev/null || echo ""); do
  [ -z "$elb" ] && continue
  tags=$(aws elb describe-tags --load-balancer-names "$elb" --region $REGION --output text --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$CLUSTER_NAME'].Value" 2>/dev/null || echo "")
  [ -n "$tags" ] && aws elb delete-load-balancer --load-balancer-name "$elb" --region $REGION 2>/dev/null || true
done

sleep 90

# Delete ENIs in VPC
if [ -n "$VPC_ID" ]; then
  for eni in $(aws ec2 describe-network-interfaces --region $REGION --filters "Name=vpc-id,Values=$VPC_ID" --query 'NetworkInterfaces[].NetworkInterfaceId' --output text 2>/dev/null || echo ""); do
    [ -z "$eni" ] && continue
    aws ec2 delete-network-interface --network-interface-id "$eni" --region $REGION 2>/dev/null || true
  done

  sleep 30

  # Delete security groups (except default)
  for sg in $(aws ec2 describe-security-groups --region $REGION --filters "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text 2>/dev/null || echo ""); do
    [ -z "$sg" ] && continue
    aws ec2 delete-security-group --group-id "$sg" --region $REGION 2>/dev/null || true
  done
fi

terraform destroy -refresh=false "$@"
