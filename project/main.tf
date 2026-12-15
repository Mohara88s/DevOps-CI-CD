provider "aws" {
  region = "eu-north-1"
}

variable "github_username" {
  type        = string
  description = "GitHub username"
}

variable "github_token" {
  type        = string
  description = "GitHub PAT"
  sensitive   = true
}

variable "jenkins_admin_password" {
  type        = string
  description = "Jenkins admin password"
  sensitive   = true
}

variable "password" {
  description = "Master password for RDS/Aurora"
  type        = string
  sensitive   = true
}

variable "grafana_admin_password" {
  type        = string
  description = "Grafana admin password"
  sensitive   = true
}

variable "django_secret_key" {
  type        = string
  description = "Django secret key"
  sensitive   = true
}

# Підключаємо модуль для S3 та DynamoDB
module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = "terraform-state-bucket-141088"
}

# Підключаємо модуль для VPC
module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
  vpc_name           = "vpc"
}

# Підключаємо модуль ECR
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "lesson-5-ecr"
  scan_on_push = true
}

module "eks" {
  source        = "./modules/eks"
  cluster_name  = "eks-cluster-demo"
  subnet_ids    = module.vpc.private_subnets
  instance_type = "t3.small"
  desired_size  = 3
  max_size      = 4
  min_size      = 2
}

data "aws_eks_cluster" "eks" {
  name       = module.eks.eks_cluster_name
  depends_on = [module.eks]
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.eks.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.eks.name, "--region", "eu-north-1"]
  }
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.eks.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.eks.name, "--region", "eu-north-1"]
    }
  }
}

resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner = "ebs.csi.aws.com"
  volume_binding_mode = "WaitForFirstConsumer"

  parameters = {
    type = "gp3"
  }

  depends_on = [
    module.eks
  ]
}

module "jenkins" {
  source                 = "./modules/jenkins"
  cluster_name           = module.eks.eks_cluster_name
  oidc_provider_arn      = module.eks.oidc_provider_arn
  oidc_provider_url      = module.eks.oidc_provider_url
  github_username        = var.github_username
  github_token           = var.github_token
  jenkins_admin_password = var.jenkins_admin_password

  providers = {
    kubernetes = kubernetes
    helm       = helm
  }

  depends_on = [
    kubernetes_storage_class_v1.gp3
  ]
}

module "argo_cd" {
  source          = "./modules/argo_cd"
  namespace       = "argocd"
  chart_version   = "5.46.4"
  github_username = var.github_username
  github_token    = var.github_token

  providers = {
    kubernetes = kubernetes
    helm       = helm
  }

  depends_on = [
    kubernetes_storage_class_v1.gp3
  ]
}

module "rds" {
  source = "./modules/rds"

  name                 = "myapp-db"
  use_aurora           = false
  aurora_replica_count = 2

  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"

  instance_class              = "db.t3.micro"
  allocated_storage           = 20
  db_name                     = "myapp"
  username                    = "postgres"
  manage_master_user_password = true
  subnet_private_ids          = module.vpc.private_subnets
  subnet_public_ids           = module.vpc.public_subnets
  publicly_accessible         = false
  vpc_id                      = module.vpc.vpc_id
  multi_az                    = true
  backup_retention_period     = 1

  parameters = {
    max_connections            = "200"
    log_statement              = "all"
    work_mem                   = "16384"
    log_min_duration_statement = "500"
  }

  tags = {
    Environment = "dev"
    Project     = "myapp"
  }
}

module "monitoring" {
  source = "./modules/monitoring"

  namespace              = "monitoring"
  grafana_admin_password = var.grafana_admin_password

  providers = {
    kubernetes = kubernetes
    helm       = helm
  }

  depends_on = [
    kubernetes_storage_class_v1.gp3
  ]
}

data "aws_secretsmanager_secret_version" "rds_master" {
  for_each = { rds = true }

  secret_id  = module.rds.master_user_secret_arn
  depends_on = [module.rds]
}

locals {
  rds_secret = try(
    jsondecode(data.aws_secretsmanager_secret_version.rds_master["rds"].secret_string),
    null
  )
}

resource "kubernetes_config_map_v1" "django_rds_config" {
  metadata {
    name      = "django-app-rds-config"
    namespace = "default"
  }

  data = {
    POSTGRES_HOST = module.rds.db_endpoint
    POSTGRES_PORT = "5432"
    POSTGRES_USER = "postgres"
    POSTGRES_DB   = "myapp"
  }

  depends_on = [
    module.eks,
    module.rds,
    kubernetes_storage_class_v1.gp3
  ]
}

resource "kubernetes_secret_v1" "django_db_secret" {
  metadata {
    name      = "django-app-db-secret"
    namespace = "default"
  }

  data = {
    POSTGRES_PASSWORD = try(local.rds_secret.password, "")
    DJANGO_SECRET_KEY = var.django_secret_key
  }

  type = "Opaque"

  depends_on = [
    module.eks,
    module.rds,
    kubernetes_storage_class_v1.gp3
  ]
}

resource "helm_release" "metrics_server" {
  name             = "metrics-server"
  namespace        = "kube-system"
  repository       = "https://kubernetes-sigs.github.io/metrics-server/"
  chart            = "metrics-server"
  create_namespace = false
  timeout          = 300
  cleanup_on_fail  = true

  depends_on = [
    module.eks,
    kubernetes_storage_class_v1.gp3
  ]
}
