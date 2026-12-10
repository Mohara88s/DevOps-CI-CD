variable "name" {
  description = "Назва RDS-інстансу або Aurora-кластера"
  type        = string
}

variable "use_aurora" {
  description = "Прапор вибору: true — створити Aurora-кластер, false — звичайний RDS-інстанс"
  type        = bool
  default     = false
}

variable "engine" {
  description = "Рушій бази даних для звичайного RDS (наприклад, postgres або mysql)"
  type        = string
  default     = "postgres"
}

variable "engine_version" {
  description = "Версія рушія для звичайного RDS"
  type        = string
  default     = "17.2"
}

variable "parameter_group_family_rds" {
  description = "Сімейство Parameter Group для звичайного RDS (наприклад, postgres17)"
  type        = string
  default     = "postgres17"
}

variable "engine_cluster" {
  description = "Рушій кластера Aurora (aurora-postgresql або aurora-mysql)"
  type        = string
  default     = "aurora-postgresql"
}

variable "engine_version_cluster" {
  description = "Версія рушія для кластера Aurora"
  type        = string
  default     = "15.3"
}

variable "parameter_group_family_aurora" {
  description = "Сімейство Cluster Parameter Group для Aurora (наприклад, aurora-postgresql15)"
  type        = string
  default     = "aurora-postgresql15"
}

variable "aurora_replica_count" {
  description = "Кількість read-replica інстансів у кластері Aurora (окрім writer)"
  type        = number
  default     = 1
}

variable "instance_class" {
  description = "Клас інстансу БД (наприклад, db.t3.micro, db.t3.medium)"
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  description = "Обсяг дискового сховища в ГБ для звичайного RDS"
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Назва бази даних, яка створюється при ініціалізації"
  type        = string
}

variable "username" {
  description = "Ім'я головного адміністратора БД"
  type        = string
}

variable "password" {
  description = "Пароль головного адміністратора БД (використовується, коли manage_master_user_password = false)"
  type        = string
  default     = null
  sensitive   = true
}

variable "manage_master_user_password" {
  description = "Керувати мастер-паролем автоматично через AWS Secrets Manager"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "ID VPC, у якій створюються мережеві ресурси БД"
  type        = string
}

variable "subnet_private_ids" {
  description = "Список ID приватних підмереж"
  type        = list(string)
}

variable "subnet_public_ids" {
  description = "Список ID публічних підмереж"
  type        = list(string)
}

variable "publicly_accessible" {
  description = "Чи має бути БД доступною ззовні (true — публічні підмережі, false — приватні)"
  type        = bool
  default     = false
}

variable "allowed_cidr_blocks" {
  description = "Список дозволених CIDR-блоків для Security Group БД (якщо порожній — використовується CIDR VPC)"
  type        = list(string)
  default     = []
}

variable "multi_az" {
  description = "Увімкнути Multi-AZ для звичайного RDS (для Aurora не застосовується — репліки задаються через aurora_replica_count)"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Кількість днів зберігання автоматичних резервних копій"
  type        = number
  default     = 7
}

variable "skip_final_snapshot" {
  description = "Пропустити створення фінального снепшоту під час видалення ресурсу"
  type        = bool
  default     = true
}

variable "parameters" {
  description = "Карта параметрів для Parameter Group (якщо null — підбирається автоматично під engine)"
  type        = map(string)
  default     = null
}

variable "tags" {
  description = "Теги для всіх ресурсів модуля"
  type        = map(string)
  default     = {}
}
