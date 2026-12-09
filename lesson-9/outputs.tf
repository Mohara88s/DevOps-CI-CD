#-------------Backend-----------------

output "s3_bucket_name" {
  description = "Name of the S3 bucket for storing Terraform state files"
  value       = module.s3_backend.s3_bucket_name
}

# output "dynamodb_table_name" {
#   description = "Name of the DynamoDB table for state locking"
#   value       = module.s3_backend.dynamodb_table_name
# }

#-------------VPC-----------------

output "vpc_id" {
  description = "ID of the created VPC"
  value       = module.vpc.vpc_id
}

output "public_subnets" {
  description = "List of public subnet IDs"
  value       = module.vpc.public_subnets
}

output "private_subnets" {
  description = "List of private subnet IDs"
  value       = module.vpc.private_subnets
}

output "internet_gateway_id" {
  description = "ID of the Internet Gateway"
  value       = module.vpc.internet_gateway_id
}

#-------------EKS-----------------

output "eks_cluster_endpoint" {
  description = "EKS API endpoint for connecting to the cluster"
  value       = module.eks.eks_cluster_endpoint
}

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.eks_cluster_name
}

output "eks_node_role_arn" {
  description = "IAM role ARN for EKS Worker Nodes"
  value       = module.eks.eks_node_role_arn
}

#-------------Jenkins-------------

output "jenkins_release" {
  value = module.jenkins.jenkins_release_name
}

output "jenkins_namespace" {
  value = module.jenkins.jenkins_namespace
}


#-------------Argo CD-------------

output "argo_cd_server_service" {
  description = "Argo CD server service"
  value       = module.argo_cd.argo_cd_server_service
}

output "argo_cd_admin_password_command" {
  description = "Команда для отримання початкового пароля адміністратора"
  value       = module.argo_cd.admin_password_command
  sensitive   = true
}


#-------------RDS / Aurora-------------

output "db_endpoint" {
  description = "Endpoint для підключення до БД (writer endpoint для Aurora або address для RDS)"
  value       = module.rds.db_endpoint
}

output "db_reader_endpoint" {
  description = "Reader endpoint для кластера Aurora (null для звичайного RDS)"
  value       = module.rds.db_reader_endpoint
}

output "db_port" {
  description = "Порт підключення до бази даних"
  value       = module.rds.db_port
}

output "db_name" {
  description = "Назва бази даних"
  value       = module.rds.db_name
}
