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
          # IRSA: lets the ESO pod assume the IAM role that can read Secrets Manager
          "eks.amazonaws.com/role-arn" = var.eso_role_arn
        }
      }
    })
  ]
}

# Must exist before ArgoCD repo secret ExternalSecret can resolve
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

# Cluster storage primitive — depends on the EBS CSI driver addon installed by the EKS module
resource "kubectl_manifest" "storage_class" {
  yaml_body = <<YAML
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: ebs-sc
provisioner: ebs.csi.aws.com
parameters:
  type: gp3
  encrypted: "true"
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
reclaimPolicy: Delete
YAML
}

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
          tls              = false # flip to true for presentation (Let's Encrypt has rate limits)
          annotations = {
            "cert-manager.io/cluster-issuer" = "letsencrypt"
          }
        }
      }
      configs = {
        params = {
          # TLS terminated at the ingress; running insecure avoids double-TLS inside the cluster
          "server.insecure" = true
        }
        cm = {
          # ECK Elasticsearch doesn't expose a standard readiness signal ArgoCD understands,
          # so this Lua script maps cluster health (green/yellow/red) to ArgoCD health states.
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
}

# ArgoCD expects repo creds as a labeled Secret; ExternalSecret pulls the token from Secrets Manager
# so we never store credentials in Terraform state or the GitOps repo.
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

  depends_on = [helm_release.external_secrets, kubectl_manifest.cluster_secret_store, helm_release.argocd]
}

# ESO needs up to ~60s to reconcile the ExternalSecret and create the repo Secret.
# ArgoCD Application CRs must not be created before the repo Secret exists or the initial sync fails.
resource "time_sleep" "wait_for_secret_sync" {
  depends_on      = [kubectl_manifest.argocd_repo_secret]
  create_duration = "60s"
}

# Root app-of-apps: syncs infra/ recursively, deploying both child Application CRs and raw manifests
resource "kubectl_manifest" "argocd_app_infrastructure" {
  yaml_body = <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: infrastructure
  namespace: argocd
spec:
  project: default
  source:
    repoURL: ${var.gitops_repo_url}
    targetRevision: HEAD
    path: infra
    directory:
      recurse: true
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
    syncOptions:
      - CreateNamespace=true
      - ServerSideApply=true
      - SkipDryRunOnMissingResource=true
YAML

  depends_on = [helm_release.argocd, time_sleep.wait_for_secret_sync]
}

# SmartCart app: Helm chart with backend, MongoDB, ingress, external secrets
resource "kubectl_manifest" "argocd_app_smartcart" {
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

  depends_on = [helm_release.argocd, time_sleep.wait_for_secret_sync]
}
