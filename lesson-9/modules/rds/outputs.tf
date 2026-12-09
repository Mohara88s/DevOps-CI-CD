output "db_endpoint" {
  description = "Endpoint бази даних (writer endpoint для Aurora або address для звичайного RDS)"
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].endpoint : aws_db_instance.standard[0].address
}

output "db_reader_endpoint" {
  description = "Reader endpoint для Aurora (null для звичайного RDS)"
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].reader_endpoint : null
}

output "db_port" {
  description = "Порт підключення до бази даних"
  value       = local.db_port
}

output "db_name" {
  description = "Назва бази даних"
  value       = var.db_name
}

output "security_group_id" {
  description = "ID Security Group бази даних"
  value       = aws_security_group.rds.id
}

output "subnet_group_name" {
  description = "Назва DB Subnet Group"
  value       = aws_db_subnet_group.default.name
}
