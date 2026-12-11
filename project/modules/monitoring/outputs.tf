output "namespace" {
  value = kubernetes_namespace_v1.monitoring.metadata[0].name
}

output "grafana_service_name" {
  value = "grafana"
}

output "prometheus_service_name" {
  value = "prometheus-server"
}
