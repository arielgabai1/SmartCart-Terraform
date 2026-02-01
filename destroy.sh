#!/bin/bash
set -euo pipefail

kubectl delete applications smartcart smartcart-apps smartcart-infrastructure -n argocd
sleep 120
kubectl get svc --all-namespaces --field-selector spec.type=LoadBalancer
terraform destroy "$@"
