# Install ArgoCD
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  wait             = true
  timeout          = 300

  depends_on = [module.compute]
}

# Repository credentials for GitLab
resource "kubernetes_secret" "argocd_repo_creds" {
  metadata {
    name      = "smartcart-repo-creds"
    namespace = "argocd"
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  type = "Opaque"

  data = {
    url      = "https://gitlab.com/arielgabai/smartcart-gitops.git"
    username = "arielgabai"
    password = var.gitlab_token
  }

  depends_on = [helm_release.argocd]
}

# App-of-Apps for infrastructure
resource "kubernetes_manifest" "app_of_apps" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "smartcart-infrastructure"
      namespace = "argocd"
      labels = {
        "app-of-apps" = "true"
      }
    }
    spec = {
      project = "default"
      source = {
        repoURL        = "https://gitlab.com/arielgabai/smartcart-gitops.git"
        targetRevision = "HEAD"
        path           = "infra-apps"
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "argocd"
      }
      syncPolicy = {
        automated = {
          prune    = true
          selfHeal = true
        }
        retry = {
          limit = 5
          backoff = {
            duration    = "20s"
            factor      = 2
            maxDuration = "5m"
          }
        }
      }
    }
  }

  depends_on = [kubernetes_secret.argocd_repo_creds]
}

# SmartCart application
resource "kubernetes_manifest" "smartcart_app" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "smartcart"
      namespace = "argocd"
    }
    spec = {
      project = "default"
      source = {
        repoURL        = "https://gitlab.com/arielgabai/smartcart-gitops.git"
        targetRevision = "HEAD"
        path           = "smartcart"
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "smartcart"
      }
      syncPolicy = {
        automated = {
          prune    = true
          selfHeal = true
        }
        retry = {
          limit = 5
          backoff = {
            duration    = "20s"
            factor      = 2
            maxDuration = "5m"
          }
        }
        syncOptions = [
          "CreateNamespace=true"
        ]
      }
    }
  }

  depends_on = [kubernetes_manifest.app_of_apps]
}
