# External Secrets Operator
resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = "1.3.2"
  namespace        = "external-secrets"
  create_namespace = true
  wait             = true
  timeout          = 300

  values = [
    yamlencode({
      installCRDs = true
      serviceAccount = {
        annotations = {
          "eks.amazonaws.com/role-arn" = module.compute.eso_role_arn
        }
      }
    })
  ]

  depends_on = [module.compute]
}

# ClusterSecretStore for AWS Secrets Manager
resource "kubectl_manifest" "cluster_secret_store" {
  yaml_body = <<YAML
apiVersion: external-secrets.io/v1
kind: ClusterSecretStore
metadata:
  name: aws-secrets-manager
spec:
  provider:
    aws:
      service: SecretsManager
      region: ${var.aws_region}
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets
            namespace: external-secrets
YAML

  depends_on = [helm_release.external_secrets]
}

# ExternalSecret for ArgoCD GitLab repository credentials
resource "kubectl_manifest" "argocd_repo_secret" {
  yaml_body = <<YAML
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: argocd-repo-creds
  namespace: argocd
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: aws-secrets-manager
    kind: ClusterSecretStore
  target:
    name: repo-smartcart-gitops
    template:
      metadata:
        labels:
          argocd.argoproj.io/secret-type: repository
      data:
        url: ${var.gitops_repo_url}
        username: ${var.gitops_username}
        password: "{{ .gitlab_token }}"
        type: git
  data:
    - secretKey: gitlab_token
      remoteRef:
        key: ${var.secrets_manager_prefix}
        property: gitlab_token
YAML

  depends_on = [kubectl_manifest.cluster_secret_store, helm_release.argocd]
}

# Wait for ExternalSecret to sync
resource "time_sleep" "wait_for_secret_sync" {
  depends_on      = [kubectl_manifest.argocd_repo_secret]
  create_duration = "30s"
}

# ArgoCD
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "9.4.1"
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  timeout          = 300

  values = [
    yamlencode({
      server = {
        ingress = {
          enabled          = true
          ingressClassName = "nginx"
          hostname         = var.argocd_domain
          annotations = {
            "external-dns.alpha.kubernetes.io/cloudflare-proxied" = "true"
          }
        }
      }
      configs = {
        params = {
          "server.insecure" = true
        }
        cm = {
          "resource.customizations.health.elasticsearch.k8s.elastic.co_Elasticsearch" = <<-LUA
            hs = {}
            if obj.status ~= nil and (obj.status.health == "green" or obj.status.health == "yellow") then
              hs.status = "Healthy"
            elseif obj.status ~= nil and obj.status.health == "red" then
              hs.status = "Degraded"
            else
              hs.status = "Progressing"
            end
            return hs
          LUA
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
    repoURL: ${var.gitops_repo_url}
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

  depends_on = [helm_release.argocd, time_sleep.wait_for_secret_sync]
}

resource "kubectl_manifest" "argocd_smartcart" {
  yaml_body = <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: smartcart
  namespace: argocd
spec:
  project: default
  source:
    repoURL: ${var.gitops_repo_url}
    targetRevision: HEAD
    path: smartcart
  destination:
    server: https://kubernetes.default.svc
    namespace: smartcart
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    retry:
      limit: 10
      backoff:
        duration: 30s
        factor: 2
        maxDuration: 10m
    syncOptions:
      - CreateNamespace=true
      - SkipDryRunOnMissingResource=true
YAML

  depends_on = [kubectl_manifest.argocd_infrastructure]
}
