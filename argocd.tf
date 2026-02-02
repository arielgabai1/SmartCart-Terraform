# GitLab token from SSM
data "aws_secretsmanager_secret_version" "smartcart_secrets" {
  secret_id = "smartcart/secrets"
}

locals {
  gitlab_token = jsondecode(data.aws_secretsmanager_secret_version.smartcart_secrets.secret_string)["gitlab_token"]
}

# ArgoCD
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  timeout          = 300

  values = [
    yamlencode({
      configs = {
        repositories = {
          smartcart-gitops = {
            url      = "https://gitlab.com/arielgabai/smartcart-gitops.git"
            username = "arielgabai"
            password = local.gitlab_token
          }
        }
      }
    })
  ]

  depends_on = [module.compute]
}

# Bootstrap Applications (after ArgoCD CRDs exist)
resource "kubectl_manifest" "argocd_infrastructure" {
  yaml_body = <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: smartcart-infrastructure
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://gitlab.com/arielgabai/smartcart-gitops.git
    targetRevision: HEAD
    path: infra-apps
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    retry:
      limit: 5
      backoff:
        duration: 20s
        factor: 2
        maxDuration: 5m
YAML

  depends_on = [helm_release.argocd]
}

resource "kubectl_manifest" "argocd_apps" {
  yaml_body = <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: smartcart-apps
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://gitlab.com/arielgabai/smartcart-gitops.git
    targetRevision: HEAD
    path: apps
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    retry:
      limit: 5
      backoff:
        duration: 20s
        factor: 2
        maxDuration: 5m
YAML

  depends_on = [kubectl_manifest.argocd_infrastructure]
}
