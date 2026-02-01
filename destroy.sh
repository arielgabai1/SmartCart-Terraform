#!/bin/bash
set -euo pipefail

# Delete Classic ELBs (likely used by NGINX controller)
for elb in $(aws elb describe-load-balancers --region ap-south-1 --output text --query 'LoadBalancerDescriptions[].LoadBalancerName'); do
  tags=$(aws elb describe-tags --load-balancer-names "$elb" --region ap-south-1 --output text --query "TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/smartcart-eks'].Value" 2>/dev/null || echo "")
  if [ -n "$tags" ]; then
    aws elb delete-load-balancer --load-balancer-name "$elb" --region ap-south-1
  fi
done

sleep 30
terraform destroy "$@"
