# ArgoCD with bootstrap configuration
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
            password = var.gitlab_token
          }
        }
      }
      server = {
        additionalApplications = [
          {
            name      = "smartcart-infrastructure"
            namespace = "argocd"
            project   = "default"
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
          },
          {
            name      = "smartcart"
            namespace = "argocd"
            project   = "default"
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
              syncOptions = ["CreateNamespace=true"]
            }
          }
        ]
      }
    })
  ]

  depends_on = [module.compute]
}
