# Lesson 9: CI/CD та GitOps пайплайн: Jenkins + Kaniko + ECR + Helm + Argo CD у кластері Amazon EKS

У цьому модулі реалізовано повний автоматизований цикл CI/CD та GitOps для
Django-застосунку в AWS (`eu-north-1`): від розгортання інфраструктури (VPC,
Amazon ECR, Amazon EKS, Jenkins та Argo CD) через Terraform і Helm до збірки
Docker-образу за допомогою **Kaniko**, оновлення тегу в Git і автоматичної
синхронізації релізу через **Argo CD**.

## Схема CI/CD та GitOps

```text
[Git Push / Запуск Jenkins Job]
                │
                ▼
     Jenkins (Kubernetes Agent)
        ├── Kaniko: збірка та push образу в Amazon ECR (lesson-5-ecr:<tag>)
        └── Git: оновлення image.tag у charts/django-app/values.yaml та push у гілку
                │
                ▼
      GitHub Repository (гілка lesson-db-module / main)
                │
                ▼
       Argo CD Application (стежить за Helm-чартом charts/django-app)
                │
                ├──────────────────────────────────────────────┐
                ▼                                              ▼
     Amazon EKS Cluster (eks-cluster-demo)         Amazon RDS / Aurora (modules/rds)
        ├── Deployment / Service / ConfigMap / HPA     ├── use_aurora = false -> aws_db_instance
        ├── Local DB Pod + Service (db-deployment.yaml, │   (наприклад, myapp-db)
        │   postgres.yaml, secret)                     └── use_aurora = true  -> aws_rds_cluster + writer
        └── Metrics Server (metrics.k8s.io)              └── Subnet Group + Security Group + Parameter Group
```

## Структура проєкту

```text
lesson-9/
│
├── main.tf                  # Головний файл для підключення модулів
├── backend.tf               # Налаштування бекенду для стейтів (S3)
├── outputs.tf               # Загальні виводи ресурсів
│
├── modules/                 # Каталог з усіма модулями
│   ├── s3-backend/          # Модуль для S3
│   │   ├── s3.tf            # Створення S3-бакета
│   │   ├── variables.tf     # Змінні для S3
│   │   └── outputs.tf       # Виведення інформації про S3
│   │
│   ├── vpc/                 # Модуль для VPC
│   │   ├── vpc.tf           # Створення VPC, підмереж, Internet Gateway
│   │   ├── routes.tf        # Налаштування маршрутизації
│   │   ├── variables.tf     # Змінні для VPC
│   │   └── outputs.tf
│   │
│   ├── ecr/                 # Модуль для ECR
│   │   ├── ecr.tf           # Створення ECR репозиторію
│   │   ├── variables.tf     # Змінні для ECR
│   │   └── outputs.tf       # Виведення URL репозиторію
│   │
│   ├── eks/                 # Модуль для Kubernetes кластера
│   │   ├── aws_ebs_csi_driver.tf     # Налаштування EBS CSI драйвера та прав
│   │   ├── eks.tf           # Створення кластера EKS
│   │   ├── node.tf          # Конфігурація Node Group (робочих вузлів)
│   │   ├── variables.tf     # Змінні для EKS
│   │   └── outputs.tf       # Виведення інформації про кластер
│   │
│   ├── rds/                 # Універсальний модуль для RDS та Aurora
│   │   ├── rds.tf           # Створення стандартного RDS-інстансу та Parameter Group
│   │   ├── aurora.tf        # Створення Aurora-кластера, writer, readers та Cluster PG
│   │   ├── shared.tf        # Спільні ресурси: DB Subnet Group та Security Group
│   │   ├── variables.tf     # Змінні модуля з типами, описами та дефолтами
│   │   └── outputs.tf       # Виводи (endpoint, reader_endpoint, port, SG, subnet group)
│   │
│   ├── jenkins/             # Модуль для Helm-установки Jenkins
│   │   ├── jenkins.tf       # Helm release для Jenkins
│   │   ├── variables.tf     # Змінні (ресурси, креденшели, values)
│   │   ├── values.yaml      # Конфігурація jenkins
│   │   └── outputs.tf       # Виводи (назва релізу та namespace)
│   │
│   └── argo_cd/             # Модуль для Helm-установки Argo CD
│       ├── argo_cd.tf       # Helm release для Argo CD
│       ├── variables.tf     # Змінні (версія чарта, namespace, repo URL тощо)
│       ├── values.yaml      # Кастомна конфігурація Argo CD
│       ├── outputs.tf       # Виводи (hostname, initial admin password)
│       └── charts/          # Helm-чарт для створення app'ів
│           ├── Chart.yaml
│           ├── values.yaml  # Список applications, repositories
│           └── templates/
│               ├── application.yaml
│               └── repository.yaml
│
├── charts/
│   └── django-app/          # Helm-чарт цільового застосунку
│       ├── templates/
│       │   ├── deployment.yaml
│       │   ├── db-deployment.yaml
│       │   ├── service.yaml
│       │   ├── configmap.yaml
│       │   ├── secret.yaml
│       │   └── hpa.yaml
│       ├── Chart.yaml
│       └── values.yaml     # Параметри образу, сервісу, HPA та ConfigMap
│
├── pic/                     # Скріншоти підтвердження працездатності
├── Jenkinsfile              # Pipeline: Kaniko build/push -> оновлення values.yaml -> git push
└── README.md                # Документація проєкту
```

## 1. Як застосувати Terraform

### Віддалений бекенд стану (Amazon S3)

Стан Terraform (`terraform.tfstate`) зберігається у віддаленому бакеті **Amazon
S3** з блокуванням через `use_lockfile = true` (без необхідності створювати
окрему таблицю DynamoDB). Якщо S3-бакет ще не існує, спершу створіть його через
модуль `s3-backend` і після цього увімкніть `backend "s3"` у `backend.tf`.

### Підготовка змінних оточення та запуск

1. Ініціалізуйте робочий каталог і підключіть бекенд:

```powershell
terraform init
```

2. Завантажте значення `GITHUB_TOKEN`, `GITHUB_USERNAME` та
   `JENKINS_ADMIN_PASSWORD` (або `TF_VAR_*`) із локального `.env` у змінні
   середовища PowerShell, щоб Terraform міг передати креденшели та пароль
   адміністратора Jenkins:

```powershell
Get-Content .env | ForEach-Object {
  if ($_ -match '^\s*([^#][^=]*?)\s*=\s*(.*)\s*$') {
    $name  = $matches[1].Trim()
    $value = $matches[2].Trim().Trim('"').Trim("'")

    if ($name -eq "GITHUB_TOKEN" -or $name -eq "TF_VAR_github_token") {
      $env:TF_VAR_github_token = $value
    }
    if ($name -eq "GITHUB_USERNAME" -or $name -eq "TF_VAR_github_username") {
      $env:TF_VAR_github_username = $value
    }
    if ($name -eq "JENKINS_ADMIN_PASSWORD" -or $name -eq "TF_VAR_jenkins_admin_password") {
      $env:TF_VAR_jenkins_admin_password = $value
    }
    if ($name -eq "DB_PASSWORD" -or $name -eq "TF_VAR_password") {
      $env:TF_VAR_password = $value
    }
  }
}
```

3. Перевірте план змін та застосуйте інфраструктуру (VPC, ECR, EKS, Jenkins,
   Argo CD):

```powershell
terraform plan
terraform apply
```

![Створена інфраструктура](./pic/fin.jpg)

4. Налаштуйте `kubectl` для роботи з кластером EKS:

```powershell
aws eks update-kubeconfig --region eu-north-1 --name eks-cluster-demo
```

Перевірка доступності API-сервера кластера EKS:

![Перевірка API-сервера EKS](./pic/complete3.jpg)

## 2. Універсальний модуль бази даних (`modules/rds`)

Модуль `modules/rds` дозволяє розгортати або **звичайний інстанс Amazon RDS**
(`use_aurora = false`), або **кластер Amazon Aurora** з writer-інстансом і
read-репліками (`use_aurora = true`). У обох режимах автоматично створюються:

- `aws_db_subnet_group` (обирає публічні або приватні підмережі залежно від
  `publicly_accessible`);
- `aws_security_group` (відкриває порт БД — `5432` для PostgreSQL /
  `aurora-postgresql` або `3306` для MySQL / `aurora-mysql`);
- Parameter Group (`aws_db_parameter_group` для стандартного RDS або
  `aws_rds_cluster_parameter_group` для Aurora) з підтримкою параметрів
  (`max_connections`, `log_statement`, `work_mem` тощо).

### Приклад використання модуля (`main.tf`)

```hcl
module "rds" {
  source = "./modules/rds"

  name                 = "myapp-db"
  use_aurora           = false
  aurora_replica_count = 2

  # --- RDS-only ---
  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"

  # Common
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  db_name                 = "myapp"
  username                = "postgres"
  password                = var.password
  subnet_private_ids      = module.vpc.private_subnets
  subnet_public_ids       = module.vpc.public_subnets
  publicly_accessible     = true
  vpc_id                  = module.vpc.vpc_id
  multi_az                = true
  backup_retention_period = 1
  parameters = {
    max_connections            = "200"
    log_min_duration_statement = "500"
  }

  tags = {
    Environment = "dev"
    Project     = "myapp"
  }
}
```

### Опис усіх змінних модуля `modules/rds`

| Змінна                          | Тип                    | За замовчуванням                                                        | Опис                                                                                                                  |
| :------------------------------ | :--------------------- | :---------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------- |
| `name`                          | `string`               | — (обов'язкова)                                                         | Базова назва інстансу RDS або кластера Aurora                                                                         |
| `use_aurora`                    | `bool`                 | `false`                                                                 | `false` — звичайний `aws_db_instance`; `true` — кластер Aurora (`aws_rds_cluster` + writer + readers)                 |
| `engine`                        | `string`               | `"postgres"`                                                            | Рушій для звичайного RDS (наприклад, `postgres`, `mysql`)                                                             |
| `engine_version`                | `string`               | `"17.2"`                                                                | Версія рушія для звичайного RDS                                                                                       |
| `parameter_group_family_rds`    | `string`               | `"postgres17"`                                                          | Сімейство Parameter Group для звичайного RDS (має відповідати `engine` та версії, наприклад `postgres17`, `mysql8.0`) |
| `engine_cluster`                | `string`               | `"aurora-postgresql"`                                                   | Рушій кластера Aurora (`aurora-postgresql` або `aurora-mysql`)                                                        |
| `engine_version_cluster`        | `string`               | `"15.3"`                                                                | Версія рушія для кластера Aurora                                                                                      |
| `parameter_group_family_aurora` | `string`               | `"aurora-postgresql15"`                                                 | Сімейство Cluster Parameter Group для Aurora (наприклад, `aurora-postgresql15`)                                       |
| `aurora_replica_count`          | `number`               | `1`                                                                     | Кількість read-replica інстансів у кластері Aurora (додатково до основного `writer`)                                  |
| `instance_class`                | `string`               | `"db.t3.micro"`                                                         | Клас обчислювального інстансу (наприклад, `db.t3.micro`, `db.t3.medium`, `db.r6g.large`)                              |
| `allocated_storage`             | `number`               | `20`                                                                    | Обсяг диска в ГБ для звичайного RDS                                                                                   |
| `db_name`                       | `string`               | — (обов'язкова)                                                         | Назва початкової бази даних усередині інстансу/кластера                                                               |
| `username`                      | `string`               | — (обов'язкова)                                                         | Ім'я головного адміністратора БД                                                                                      |
| `password`                      | `string` (`sensitive`) | — (обов'язкова)                                                         | Пароль головного адміністратора БД (передається через `var.password` / `TF_VAR_password`)                             |
| `vpc_id`                        | `string`               | — (обов'язкова)                                                         | ID VPC, у якій створюються Security Group та Subnet Group                                                             |
| `subnet_private_ids`            | `list(string)`         | — (обов'язкова)                                                         | Список ID приватних підмереж з модуля VPC                                                                             |
| `subnet_public_ids`             | `list(string)`         | — (обов'язкова)                                                         | Список ID публічних підмереж з модуля VPC                                                                             |
| `publicly_accessible`           | `bool`                 | `false`                                                                 | Визначає, чи доступний ресурс ззовні та які підмережі обирає Subnet Group (`true` — публічні, `false` — приватні)     |
| `multi_az`                      | `bool`                 | `false`                                                                 | Вмикає Multi-AZ конфігурацію для звичайного RDS                                                                       |
| `backup_retention_period`       | `number`               | `7`                                                                     | Кількість днів зберігання автоматичних резервних копій                                                                |
| `skip_final_snapshot`           | `bool`                 | `true`                                                                  | Пропускає створення фінального снепшоту під час видалення ресурсу (`terraform destroy`)                               |
| `parameters`                    | `map(string)`          | `max_connections = "200"`, `log_statement = "all"`, `work_mem = "4096"` | Карта параметрів для Parameter Group / Cluster Parameter Group                                                        |
| `tags`                          | `map(string)`          | `{}`                                                                    | Теги для ресурсів модуля                                                                                              |

### Як змінити тип БД, рушій або клас інстансу

- **Перемкнутися між звичайною RDS та Aurora:** змініть `use_aurora = false` на
  `use_aurora = true` (або навпаки) у `main.tf` та виконайте `terraform plan` і
  `terraform apply`.
- **Змінити рушій та версію звичайного RDS (наприклад, на MySQL 8.0):**
  встановіть `use_aurora = false`, `engine = "mysql"`,
  `engine_version = "8.0.39"` (актуальну підтримувану версію) та
  `parameter_group_family_rds = "mysql8.0"`.
- **Змінити рушій та версію Aurora (наприклад, на Aurora MySQL):** встановіть
  `use_aurora = true`, `engine_cluster = "aurora-mysql"`,
  `engine_version_cluster = "8.0.mysql_aurora.3.05.2"` (підтримувану версію) та
  `parameter_group_family_aurora = "aurora-mysql8.0"`.
- **Змінити клас інстансу або кількість рідерів Aurora:** оновіть
  `instance_class` (наприклад, з `db.t3.micro` на `db.t3.medium`) та, за
  потреби, `aurora_replica_count`.

### Перевірка запущеної бази даних в AWS

![Статус бази даних myapp-db в AWS](./pic/myapp-db.jpg)

## 3. Як перевірити Jenkins job

Jenkins працює у кластері та запускає збірки на динамічному **Kubernetes Agent**
із контейнерами для **Kaniko** та **Git**.

1. Отримайте зовнішню адресу сервісу Jenkins (`LoadBalancer`):

```powershell
kubectl get svc -n jenkins
```

![Сервіс Jenkins у кластері](./pic/jenkins1.jpg)

2. Відкрийте веб-інтерфейс Jenkins за отриманим `EXTERNAL-IP`, увійдіть під
   логіном `admin` та паролем із `JENKINS_ADMIN_PASSWORD` (з `.env`), перейдіть
   до job/pipeline (`goit-django-docker` та `seed-job`) і запустіть збірку
   (**Build Now**).

![Інтерфейс Jenkins та статус успішних збірок](./pic/jenkins.jpg)

3. Перевірте **Console Output** обраної збірки (`#6`), щоб переконатися, що
   кожен етап `Jenkinsfile` завершився успішно (`SUCCESS`):
   - **Kaniko** зібрав Docker-образ із `Dockerfile` і завантажив його до
     `548088752866.dkr.ecr.eu-north-1.amazonaws.com/lesson-5-ecr` із новим тегом
     (`build-6`).
   - **Git** оновив поле `image.tag` у `charts/django-app/values.yaml` та зробив
     коміт (`chore(ci): update image tag to build-6 [skip ci]`) і `git push` у
     цільову гілку репозиторію з використанням GitHub credentials.

4. Перевірте наявність тегу в ECR та свіжого коміту в репозиторії:

```powershell
aws ecr describe-images --region eu-north-1 --repository-name lesson-5-ecr
git pull
```

## 3. Як побачити результат в Argo CD

Argo CD відстежує Helm-чарт `charts/django-app` у Git-репозиторії та автоматично
синхронізує стан ресурсів у кластері EKS після появи нового коміту з оновленим
тегом образу.

1. Отримайте зовнішню адресу сервісу Argo CD (`argo-cd-argocd-server` типу
   `LoadBalancer`) та початковий пароль адміністратора (логін `admin`):

```powershell
kubectl get svc -n argocd
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | ForEach-Object { [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($_)) }
```

![Сервіс Argo CD у кластері](./pic/argo-cd1.jpg)

2. Відкрийте UI Argo CD за отриманим `EXTERNAL-IP` та знайдіть застосунок
   (`django-app`).

3. Перевірте статус застосунку та дерево ресурсів (`ConfigMap`, `Service`,
   `Deployment`, `HPA`, `Pods`):
   - **App Health:** `Healthy`.
   - **Sync Status:** `Synced` (автоматично підтягнуто коміт
     `chore(ci): update image tag to build-6 [skip ci]`).
   - **Last Sync:** `Sync OK`.

![Статус застосунку django-app та дерево ресурсів в Argo CD](./pic/argo-cd.jpg)

4. Перевірте стан подів, сервісів, метрик HPA та актуальний тег образу в
   кластері через `kubectl`:

```powershell
kubectl get pods -A
kubectl get pods -n default -o wide
kubectl get deploy -n default -o jsonpath="{range .items[*]}{.metadata.name}{'\t'}{.spec.template.spec.containers[*].image}{'\n'}{end}"
kubectl get svc -n default
kubectl top pods
kubectl get hpa
```

Приклад перевірки метрик споживання ресурсів подів та роботи
`HorizontalPodAutoscaler`:

![Метрики ресурсів подів та статус HPA](./pic/complete2.jpg)

5. Переконайтеся, що поди `django-app-django-*` мають статус `Running` (`1/1`)
   та використовують новий тег образу з ECR, а сервіс отримав адресу
   `LoadBalancer`.

## Очищення ресурсів

Щоб уникнути зайвих витрат в AWS, після перевірки завдання видаліть ресурси:

```powershell
terraform destroy -auto-approve
```

_(Увага: повне видалення інфраструктури через `terraform destroy` також видаляє
S3-бакет зі стейтом Terraform, тому за потреби повторного запуску спочатку знову
створюється бекенд/стейт за логікою `s3-backend`.)_
