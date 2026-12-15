# Final Project: CI/CD, GitOps та моніторинг у кластері Amazon EKS

Повний автоматизований цикл розгортання інфраструктури, CI/CD, GitOps та
моніторингу для Django-застосунку в AWS (`eu-north-1`) з використанням
**Terraform** та **Helm**: від створення хмарного середовища (VPC, Amazon ECR,
Amazon EKS, Amazon RDS, Jenkins, Argo CD, Prometheus, Grafana) до збірки
Docker-образу через **Kaniko**, оновлення тегу в Git, синхронізації релізу через
**Argo CD** та візуалізації метрик у **Grafana**.

## Схема CI/CD та GitOps

```
[Git Push / Запуск Jenkins Job]
                │
                ▼
     Jenkins (Kubernetes Agent)
        ├── Kaniko: збірка та push образу в Amazon ECR (lesson-5-ecr:<tag>)
        └── Git: оновлення image.tag у charts/django-app/values.yaml та push у гілку
                │
                ▼
      GitHub Repository (гілка final-project / main)
                │
                ▼
       Argo CD Application (стежить за Helm-чартом charts/django-app)
                │
                ├──────────────────────────────────────────────┐
                ▼                                              ▼
     Amazon EKS Cluster (eks-cluster-demo)           Amazon RDS / Aurora (modules/rds)
        ├── Deployment / Service / ConfigMap / HPA      ├── use_aurora = false -> aws_db_instance
        ├── Local DB Pod + Service (db-deployment.yaml, │   (наприклад, myapp-db)
        │   postgres.yaml, secret)                      └── use_aurora = true  -> aws_rds_cluster + writer
        ├── Metrics Server (metrics.k8s.io)             └── Subnet Group + Security Group + Parameter Group
        └── Monitoring Stack (namespace: monitoring)
            ├── Prometheus (збір метрик кластера)
            └── Grafana (дашборди та візуалізація)

```

## Структура проєкту

```
project/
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
│   ├── monitoring/          # Розгортання Prometheus та Grafana через Helm
│   │   ├── variables.tf     # Вхідні змінні (namespace, версії чартів, пароль Grafana)
│   │   ├── monitoring.tf    # Namespace та helm_release для Prometheus і Grafana
│   │   └── outputs.tf       # Виводи (namespace, назви сервісів)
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
├── Django/                       # Код застосунку, конфігурація та CI/CD
│   ├── app/                      # Django-проєкт
│   │   ├── goit/
│   │   ├── .env                  # Локальні змінні середовища
│   │   ├── .env.example          # Шаблон змінних середовища
│   │   ├── manage.py             # Керування Django-командами
│   │   └── requirements.txt      # Python-залежності
│   ├── nginx/                    # Конфігурація Nginx
│   ├── docker-compose.yaml       # Локальне оркестрування сервісів
│   ├── Dockerfile                # Образ Django-застосунку для Kaniko / Docker
│   └── Jenkinsfile               # Пайплайн збірки та оновлення маніфестів
│
├── pic/                     # Скріншоти підтвердження працездатності
└── README.md                # Документація проєкту

```

## 1. Підготовка та розгортання інфраструктури (Terraform)

### Віддалений бекенд стану (Amazon S3)

Стан Terraform (`terraform.tfstate`) зберігається у віддаленому бакеті **Amazon
S3** із блокуванням через `use_lockfile = true`. Якщо S3-бакет ще не існує,
спершу створіть його через модуль `s3_backend` і після цього активуйте
конфігурацію `backend "s3"` у `backend.tf`.

### Крок 1. Ініціалізація та передача змінних оточення

1. Створіть локальний файл `.env` у корені каталогу `project/` (файл додано до
   `.gitignore` і не потрапляє в репозиторій):

```env
GITHUB_USERNAME=<ваш_github_username>
GITHUB_TOKEN=<ваш_github_pat>
JENKINS_ADMIN_PASSWORD=<пароль_адміністратора_jenkins>
DB_PASSWORD=<пароль_бази_даних>
GRAFANA_ADMIN_PASSWORD=<пароль_адміністратора_grafana>
```

2. Завантажте змінні з `.env` у поточну сесію PowerShell (у формат `TF_VAR_*`):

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
    if ($name -eq "GRAFANA_ADMIN_PASSWORD" -or $name -eq "TF_VAR_grafana_admin_password") {
      $env:TF_VAR_grafana_admin_password = $value
    }
    if ($name -eq "DJANGO_SECRET_KEY" -or $name -eq "TF_VAR_django_secret_key") {
      $env:TF_VAR_django_secret_key = $value
    }
  }
}
```

3. Ініціалізуйте модулі та провайдери, перевірте конфігурацію й розгорніть
   інфраструктуру:

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

![jenkins](./pic/1.jpg)

### Крок 2. Налаштування `kubectl` та перевірка стану кластера

Оновіть конфігурацію `kubectl` для доступу до створеного кластера EKS:

```powershell
aws eks update-kubeconfig --region eu-north-1 --name eks-cluster-demo
kubectl get nodes
```

![jenkins](./pic/2.jpg)

Перевірте стан усіх розгорнутих компонентів у відповідних неймспейсах:

```powershell
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
```

![jenkins](./pic/3.jpg) ![argocd](./pic/4.jpg) ![monitoring](./pic/5.jpg)

---

## 2. Доступність сервісів та перевірка моніторингу

### Jenkins

1. Прокиньте локальний порт до сервісу Jenkins:

```powershell
kubectl port-forward svc/jenkins 8080:80 -n jenkins
```

![jenkins](./pic/6.jpg)

2. Відкрийте у браузері `http://localhost:8080` (логін: `admin`, пароль:
   значення `JENKINS_ADMIN_PASSWORD`).

![jenkins](./pic/7.jpg)

### Argo CD

1. Отримайте початковий пароль адміністратора Argo CD (логін: `admin`):

```powershell
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | ForEach-Object { [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($_)) }
```

2. Прокиньте порт до `argo-cd-argocd-server`:

```powershell
kubectl port-forward svc/argo-cd-argocd-server 8081:443 -n argocd
```

![argocd](./pic/8.jpg)

3. Відкрийте у браузері `https://localhost:8081`.

![argocd](./pic/9.jpg)

### Prometheus та Grafana (Моніторинг)

1. Прокиньте порт до сервісу Grafana:

```powershell
kubectl port-forward svc/grafana 3000:80 -n monitoring
```

![monitoring](./pic/10.jpg)

2. Відкрийте у браузері `http://localhost:3000` (логін: `admin`, пароль:
   значення `GRAFANA_ADMIN_PASSWORD`).
3. Перейдіть у **Connections → Data sources** — джерело даних `Prometheus`
   (`http://prometheus-server.monitoring.svc.cluster.local`) підключається
   автоматично через модуль `modules/monitoring`. Імпортуйте стандартний дашборд
   Kubernetes (наприклад, ID `315` або `6417`) для перегляду метрик CPU, пам'яті
   та мережі кластера. Дашборд з ID `1860` імпортовано за замовчуванням.

![monitoring](./pic/11.jpg) ![monitoring](./pic/12.jpg)

4. За потреби прямого доступу до веб-інтерфейсу Prometheus виконайте:

```powershell
kubectl port-forward svc/prometheus-server 9090:80 -n monitoring
```

та відкрийте у браузері `http://localhost:9090`

![monitoring](./pic/13.jpg) ![monitoring](./pic/14.jpg)

---

## 3. Перевірка CI/CD (Jenkins + Kaniko + ECR) та GitOps (Argo CD)

### Запуск пайплайна у Jenkins

1. У веб-інтерфейсі Jenkins (`http://localhost:8080`) перейдіть до
   pipeline-завдання (наприклад, `goit-django-docker`) та натисніть **Build
   Now**.
2. Збірка виконується на динамічному **Kubernetes Agent**, де:
   - **Kaniko** збирає Docker-образ з `Dockerfile` без використання
     привілейованого Docker-демона та завантажує його в Amazon ECR
     (`lesson-5-ecr:<tag>`).
   - **Git** оновлює значення `image.tag` у файлі
     `charts/django-app/values.yaml` та виконує `git push` у репозиторій.
3. Перевірте наявність зібраного образу в Amazon ECR:

```powershell
aws ecr describe-images --region eu-north-1 --repository-name lesson-5-ecr
```

### Синхронізація та автомасштабування в Argo CD

1. В інтерфейсі Argo CD (`https://localhost:8081`) переконайтеся, що застосунок
   `django-app` має статус:
   - **App Health:** `Healthy`
   - **Sync Status:** `Synced`
2. Перевірте запущені поди застосунку, актуальний тег образу та роботу
   `HorizontalPodAutoscaler` (HPA):

```powershell
kubectl get pods -n default -o wide
kubectl get deploy -n default -o jsonpath="{range .items[*]}{.metadata.name}{'\t'}{.spec.template.spec.containers[*].image}{'\n'}{end}"
kubectl get svc -n default
kubectl get hpa
kubectl top pods
```

![monitoring](./pic/15.jpg)

---

## 4. Універсальний модуль бази даних (`modules/rds`)

Модуль `modules/rds` підтримує два режими роботи:

- `use_aurora = false` — розгортає стандартний інстанс **Amazon RDS**
  (`aws_db_instance`) з `aws_db_parameter_group`.
- `use_aurora = true` — розгортає відмовостійкий кластер **Amazon Aurora**
  (`aws_rds_cluster` + writer + read-репліки) з
  `aws_rds_cluster_parameter_group`.

У обох режимах автоматично створюються `aws_db_subnet_group` та
`aws_security_group` із відкритим портом БД (`5432` для PostgreSQL / `3306` для
MySQL) для CIDR поточної VPC.

> **Ротація пароля БД:** При `manage_master_user_password = true` після зміни
> або ротації пароля в AWS Secrets Manager необхідно оновити Kubernetes Secret
> (`django-app-db-secret`) через `terraform apply` (у продакшн-середовищі для
> автоматичної синхронізації використовують External Secrets Operator або CSI
> Secret Provider).

### Перевірка бази даних в AWS

```powershell
aws rds describe-db-instances --region eu-north-1 --db-instance-identifier myapp-db --query "DBInstances[0].{Status:DBInstanceStatus,Endpoint:Endpoint.Address,Engine:Engine,Version:EngineVersion}"
```

### Основні параметри модуля `modules/rds`

| Змінна                        | Тип            | За замовчуванням      | Опис                                                                  |
| :---------------------------- | :------------- | :-------------------- | :-------------------------------------------------------------------- |
| `name`                        | `string`       | _(обов'язкова)_       | Базова назва інстансу RDS або кластера Aurora                         |
| `use_aurora`                  | `bool`         | `false`               | `false` — стандартний RDS; `true` — кластер Aurora                    |
| `engine`                      | `string`       | `"postgres"`          | Рушій для RDS (`postgres`, `mysql`)                                   |
| `engine_version`              | `string`       | `"17.2"`              | Версія рушія для RDS (у `main.tf` задано `"17.12"`)                   |
| `parameter_group_family_rds`  | `string`       | `"postgres17"`        | Сімейство Parameter Group для RDS                                     |
| `engine_cluster`              | `string`       | `"aurora-postgresql"` | Рушій для Aurora (`aurora-postgresql`, `aurora-mysql`)                |
| `aurora_replica_count`        | `number`       | `1`                   | Кількість read-реплік у кластері Aurora                               |
| `instance_class`              | `string`       | `"db.t3.micro"`       | Клас обчислювального інстансу БД                                      |
| `allocated_storage`           | `number`       | `20`                  | Обсяг диска в ГБ для стандартного RDS                                 |
| `db_name`                     | `string`       | _(обов'язкова)_       | Назва початкової бази даних                                           |
| `username`                    | `string`       | _(обов'язкова)_       | Ім'я адміністратора БД                                                |
| `manage_master_user_password` | `bool`         | `false`               | Автоматичне керування паролем через AWS Secrets Manager               |
| `vpc_id`                      | `string`       | _(обов'язкова)_       | ID VPC для створення Security Group та Subnet Group                   |
| `subnet_private_ids`          | `list(string)` | _(обов'язкова)_       | Список ID приватних підмереж                                          |
| `subnet_public_ids`           | `list(string)` | _(обов'язкова)_       | Список ID публічних підмереж                                          |
| `publicly_accessible`         | `bool`         | `false`               | Публічна доступність БД (`false` — розміщення у приватних підмережах) |
| `multi_az`                    | `bool`         | `false`               | Multi-AZ відмовостійкість для звичайного RDS                          |
| `backup_retention_period`     | `number`       | `7`                   | Термін зберігання резервних копій у днях                              |
| `skip_final_snapshot`         | `bool`         | `true`                | Пропускати фінальний снепшот під час `terraform destroy`              |

---

## 5. Видалення ресурсів та безпека витрат

> ⚠️ **УВАГА!** Після завершення перевірки обов'язково видаліть хмарні ресурси,
> щоб уникнути нарахування оплати за EKS, EC2-ноди та RDS.

1. Видаліть створену інфраструктуру:

```powershell
terraform destroy -auto-approve
```

2. **Порядок повторного запуску після видалення:** під час повного
   `terraform destroy` також видаляється S3-бакет із модулем `s3_backend`, який
   використовується для збереження стану Terraform (`backend.tf`). Якщо ви
   плануєте розгорнути інфраструктуру повторно з нуля:
   - Тимчасово закоментуйте блок `backend "s3"` у `backend.tf`.
   - Виконайте `terraform init` та `terraform apply -target=module.s3_backend`,
     щоб знову створити бакет.
   - Поверніть блок `backend "s3"`, виконайте `terraform init -migrate-state` і
     запустіть повний `terraform apply`.
