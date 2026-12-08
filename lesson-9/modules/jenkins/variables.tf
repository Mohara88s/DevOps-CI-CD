variable "cluster_name" {
  description = "Назва Kubernetes кластера"
  type        = string
}

variable "github_username" {
  type        = string
  description = "GitHub username for JCasC credentials"
}

variable "github_token" {
  type        = string
  description = "GitHub Personal Access Token for JCasC credentials"
  sensitive   = true
}

variable "oidc_provider_arn" {
  type        = string
  description = "ARN of the EKS OIDC provider"
}

variable "oidc_provider_url" {
  type        = string
  description = "URL of the EKS OIDC provider"
}

variable "jenkins_admin_password" {
  type        = string
  description = "Jenkins admin password"
  sensitive   = true
}
