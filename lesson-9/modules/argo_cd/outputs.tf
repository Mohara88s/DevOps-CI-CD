output "argo_cd_server_service" {
  description = "Argo CD server service"
  value       = "argo-cd-argocd-server.${var.namespace}.svc.cluster.local"
}

output "admin_password_command" {
  description = "Команда для отримання початкового пароля адміністратора"
  value       = "kubectl -n ${var.namespace} get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | ForEach-Object { [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($_)) }"
  sensitive   = true
}
