#!/bin/bash
set -euo pipefail

VPC_ID=$(terraform output -raw vpc_id 2>/dev/null || echo "")

# Delete ELBs
for elb in $(aws elb describe-load-balancers --region ap-south-1 --output text --query 'LoadBalancerDescriptions[].LoadBalancerName' 2>/dev/null); do
  tags=$(aws elb describe-tags --load-balancer-names "$elb" --region ap-south-1 --output text --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/smartcart-eks'].Value" 2>/dev/null || echo "")
  if [ -n "$tags" ]; then
    aws elb delete-load-balancer --load-balancer-name "$elb" --region ap-south-1
  fi
done

# Wait for ENIs to detach
sleep 60

# Delete leftover ENIs in VPC
if [ -n "$VPC_ID" ]; then
  for eni in $(aws ec2 describe-network-interfaces --region ap-south-1 --filters "Name=vpc-id,Values=$VPC_ID" --query 'NetworkInterfaces[?Status==`available`].NetworkInterfaceId' --output text 2>/dev/null); do
    aws ec2 delete-network-interface --network-interface-id "$eni" --region ap-south-1 2>/dev/null || true
  done
fi

terraform destroy "$@"
