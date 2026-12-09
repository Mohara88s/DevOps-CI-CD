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
    GitHub Repository (гілка lesson-8-9 / main)
              │
              ▼
     Argo CD Application (стежить за Helm-чартом)
              │
              ▼
   Amazon EKS Cluster (eks-cluster-demo)
      └── Deployment / Service / ConfigMap / HPA (django-app)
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
    $name = $matches[1].Trim()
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

## 2. Як перевірити Jenkins job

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
