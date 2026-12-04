variable "name" {
  description = "Назва Helm-релізу Argo CD"
  type        = string
  default     = "argo-cd"
}

variable "namespace" {
  description = "Kubernetes namespace для Argo CD"
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Версія Helm-чарта Argo CD"
  type        = string
  default     = "5.46.4"
}

variable "github_username" {
  description = "GitHub username для доступу до репозиторію"
  type        = string
}

variable "github_token" {
  description = "GitHub Personal Access Token для доступу до репозиторію"
  type        = string
  sensitive   = true
}
