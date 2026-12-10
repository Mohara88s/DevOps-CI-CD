data "aws_vpc" "this" {
  id = var.vpc_id
}

locals {
  active_engine = var.use_aurora ? var.engine_cluster : var.engine
  is_mysql      = startswith(local.active_engine, "mysql") || endswith(local.active_engine, "mysql")
  db_port       = local.is_mysql ? 3306 : 5432
  ingress_cidrs = length(var.allowed_cidr_blocks) > 0 ? var.allowed_cidr_blocks : [data.aws_vpc.this.cidr_block]

  default_postgres_parameters = {
    max_connections = "200"
    log_statement   = "all"
    work_mem        = "16384"
  }

  default_mysql_parameters = {
    max_connections  = "200"
    general_log      = "1"
    sort_buffer_size = "4194304"
  }

  effective_parameters = var.parameters != null ? var.parameters : (
    local.is_mysql ? local.default_mysql_parameters : local.default_postgres_parameters
  )
}

# Subnet group (used by both RDS and Aurora)
resource "aws_db_subnet_group" "default" {
  name       = "${var.name}-subnet-group"
  subnet_ids = var.publicly_accessible ? var.subnet_public_ids : var.subnet_private_ids
  tags       = var.tags
}

# Security group (used by both RDS and Aurora)
resource "aws_security_group" "rds" {
  name        = "${var.name}-sg"
  description = "Security group for RDS / Aurora database"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = local.db_port
    to_port     = local.db_port
    protocol    = "tcp"
    cidr_blocks = local.ingress_cidrs
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}
