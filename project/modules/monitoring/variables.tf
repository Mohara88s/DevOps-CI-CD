variable "namespace" {
  type        = string
  default     = "monitoring"
  description = "Kubernetes namespace for monitoring stack"
}

variable "prometheus_chart_version" {
  type        = string
  default     = null
  description = "Optional pinned version for prometheus-community/prometheus chart"
}

variable "grafana_chart_version" {
  type        = string
  default     = null
  description = "Optional pinned version for grafana/grafana chart"
}

variable "grafana_admin_password" {
  type        = string
  sensitive   = true
  description = "Admin password for Grafana"
}
