# Lesson 7: Розгортання Django у кластері Amazon EKS за допомогою Helm

У цьому модулі реалізовано повний цикл розгортання Django-застосунку в AWS: від
створення інфраструктури (VPC, ECR, Amazon EKS) за допомогою Terraform до збірки
Docker-образу, завантаження його в Amazon ECR (`lesson-5-ecr`) та деплою в
кластер `eks-cluster-demo` (регіон `eu-north-1`) через власний Helm-чарт
(`charts/django-app`).

## Структура проєкту

```text
lesson-7/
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
│   │   ├── eks.tf           # Створення кластера EKS
│   │   ├── node.tf          # Конфігурація Node Group (робочих вузлів)
│   │   ├── variables.tf     # Змінні для EKS
│   │   └── outputs.tf       # Виведення інформації про кластер
│
├── charts/
│   └── django-app/
│       ├── templates/
│       │   ├── deployment.yaml
│       │   ├── service.yaml
│       │   ├── configmap.yaml
│       │   └── hpa.yaml
│       ├── Chart.yaml
│       └── values.yaml     # Параметри образу, сервісу, HPA та ConfigMap
│
├── pic/                     # Скріншоти підтвердження працездатності
└── README.md                # Документація проєкту
```

## Крок 1. Розгортання інфраструктури через Terraform

Інфраструктура (VPC, ECR-репозиторій `lesson-5-ecr`, кластер EKS
`eks-cluster-demo` та група вузлів) описується декларативно за допомогою
Terraform.

### Як працює віддалений backend (Amazon S3)

У файлі `backend.tf` налаштовано віддалене зберігання стану Terraform
(`terraform.tfstate`) в **Amazon S3**:

- **Централізоване зберігання:** файл стану зберігається в захищеному S3-бакеті
  з увімкненим версіонуванням, що дозволяє відстежувати історію змін і
  відновлювати попередні версії.
- **Блокування стану (State Locking):** використовується вбудований механізм
  блокування S3 (`use_lockfile = true`), який створює lock-файл безпосередньо в
  бакеті під час виконання `terraform apply` та запобігає одночасному зміненню
  інфраструктури без необхідності піднімати окрему таблицю DynamoDB.

_(Примітка: якщо S3-бакет ще не створений, спочатку розгорніть модуль
`s3-backend` із локальним стейтом, а потім увімкніть `backend "s3"` у
`backend.tf` та мігруйте стан)._

### Команди розгортання інфраструктури

1. Ініціалізація робочого каталогу, завантаження провайдерів та підключення до
   S3-бекенду:

```powershell
terraform init
```

2. Перевірка плану змін:

```powershell
terraform plan
```

3. Створення інфраструктури в AWS:

```powershell
terraform apply
```

4. Оновлення конфігурації `kubectl` для підключення до створеного кластера EKS:

```powershell
aws eks update-kubeconfig --region eu-north-1 --name eks-cluster-demo
```

## Крок 2. Збірка та завантаження Docker-образу в Amazon ECR

Після створення ECR-репозиторію `lesson-5-ecr` необхідно зібрати Docker-образ
Django-застосунку та завантажити його в реєстр AWS.

1. Авторизація Docker у приватному реєстрі Amazon ECR:

```powershell
aws ecr get-login-password --region eu-north-1 | docker login --username AWS --password-stdin 548088752866.dkr.ecr.eu-north-1.amazonaws.com
```

2. Збірка локального Docker-образу (виконується з директорії, де знаходиться
   `Dockerfile` застосунку):

```powershell
docker build -t lesson-5-ecr .
```

3. Тегування образу під URL репозиторію в ECR:

```powershell
docker tag lesson-5-ecr:latest 548088752866.dkr.ecr.eu-north-1.amazonaws.com/lesson-5-ecr:latest
```

4. Завантаження (push) образу в Amazon ECR:

```powershell
docker push 548088752866.dkr.ecr.eu-north-1.amazonaws.com/lesson-5-ecr:latest
```

## Крок 3. Архітектура та компоненти Helm-чарту

Чарт розташований за шляхом `charts/django-app/` і містить:

- `Chart.yaml` — метадані чарту (`name: django-app`, версія чарту та
  застосунку).
- `values.yaml` — конфігурація за замовчуванням:
  - `image` — репозиторій в ECR
    (`548088752866.dkr.ecr.eu-north-1.amazonaws.com/lesson-5-ecr`), тег образу
    (`latest`) та політика завантаження (`IfNotPresent`).
  - `service` — сервіс типу `LoadBalancer` (порт `80` назовні, `8000` у
    контейнер).
  - `autoscaler` — налаштування `HorizontalPodAutoscaler` (`minReplicas: 2`,
    `maxReplicas: 6`, цільове завантаження CPU `70%`).
  - `resources` — запити (`requests`) та обмеження (`limits`) для CPU і пам'яті.
  - `config` — змінні середовища для `ConfigMap` (налаштування підключення до БД
    з теми 4).
- `templates/deployment.yaml` — `Deployment` із образом Django,
  лімітами/запитами ресурсів та підключенням змінних із `ConfigMap` через
  `envFrom`.
- `templates/service.yaml` — `Service` типу `LoadBalancer` для зовнішнього
  доступу до подів.
- `templates/configmap.yaml` — `ConfigMap` зі змінними середовища з
  `values.config`.
- `templates/hpa.yaml` — `HorizontalPodAutoscaler` (`autoscaling/v2`) для
  автоматичного масштабування подів від 2 до 6 при перевищенні 70% CPU.

## Крок 4. Перевірка та розгортання Helm-чарту в EKS

1. Перевірка синтаксису та структури Helm-чарту:

```powershell
helm lint .\charts\django-app
```

2. Попередній рендер маніфестів (опційно):

```powershell
helm template my-django .\charts\django-app
```

3. Встановлення або оновлення релізу в кластері EKS:

```powershell
helm upgrade --install my-django .\charts\django-app
```

4. Встановлення `metrics-server` (потрібен для збору метрик CPU та коректної
   роботи HPA):

```powershell
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
```

## Крок 5. Перевірка та оцінка працездатності

1. Перевірити стан вузлів, релізу та створених об'єктів Kubernetes:

```powershell
kubectl get nodes
helm list
kubectl get deploy,svc,cm,hpa,pods
```

Результат виконання:

![Результат виконання](./pic/complete1.jpg)

2. Перевірити метрики ресурсів подів та стан автоскейлера:

```powershell
kubectl top pods
kubectl get hpa
```

Результат виконання:

![Результат виконання](./pic/complete2.jpg)

### Критерії коректної роботи

- Вузли кластера в стані `Ready`, реліз `my-django` має статус `deployed`.
- Поди `my-django-django-*` запущені (`Running`, `READY 1/1`, без
  `CrashLoopBackOff` або `OOMKilled`).
- `Service` має тип `LoadBalancer` і після ініціалізації отримує зовнішню адресу
  (`EXTERNAL-IP` / DNS-ім'я балансувальника у виводі `kubectl get svc`), за якою
  застосунок доступний через порт `80`.
- `ConfigMap` створений і підключений до `Deployment` через `envFrom`.
- `HPA` (`my-django-hpa`) показує `MINPODS: 2`, `MAXPODS: 6` і цільове значення
  CPU `70%` (після запуску `metrics-server` у колонці `TARGETS` з'являється
  поточне завантаження CPU замість `<unknown>`).

## Очищення ресурсів (за потреби)

1. Видалення Helm-релізу з кластера:

```powershell
helm uninstall my-django
```

2. Видалення інфраструктури AWS (після видалення `LoadBalancer`, щоб уникнути
   завислих мережевих ресурсів):

```powershell
terraform destroy -auto-approve
```

Get-Content .env | ForEach-Object { if
($_ -match '^\s*([^#][^=]*?)\s*=\s*(.*)\s*$') {
$name = $matches[1].Trim()
    $value = $matches[2].Trim().Trim('"').Trim("'")
    if ($name
-eq "GITHUB_TOKEN" -or
$name -eq "TF_VAR_github_token") {
      $env:TF_VAR_github_token = $value
    }
    if ($name
-eq "GITHUB_USERNAME" -or
$name -eq "TF_VAR_github_username") {
$env:TF_VAR_github_username = $value } } }

terraform apply

aws eks update-kubeconfig --region eu-north-1 --name eks-cluster-demo
