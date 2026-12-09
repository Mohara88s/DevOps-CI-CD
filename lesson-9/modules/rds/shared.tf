locals {
  active_engine = var.use_aurora ? var.engine_cluster : var.engine
  db_port       = startswith(local.active_engine, "mysql") || endswith(local.active_engine, "mysql") ? 3306 : 5432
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
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}
