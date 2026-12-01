# Lesson 7: Розгортання Django у кластері Amazon EKS за допомогою Helm

У цьому модулі реалізовано власний Helm-чарт (`charts/django-app`) для
розгортання Django-застосунку в кластері Amazon EKS (`eks-cluster-demo`, регіон
`eu-north-1`) з використанням Docker-образу з Amazon ECR (`lesson-5-ecr`).

## Структура проєкту

```text
lesson-7/
│
├── main.tf                  # Головний файл для підключення модулів
├── backend.tf               # Налаштування бекенду для стейтів (S3 + DynamoDB
├── outputs.tf               # Загальні виводи ресурсів
│
├── modules/                 # Каталог з усіма модулями
│   ├── s3-backend/          # Модуль для S3 та DynamoDB
│   │   ├── s3.tf            # Створення S3-бакета
│   │   ├── dynamodb.tf      # Створення DynamoDB
│   │   ├── variables.tf     # Змінні для S3
│   │   └── outputs.tf       # Виведення інформації про S3 та DynamoDB
│   │
│   ├── vpc/                 # Модуль для VPC
│   │   ├── vpc.tf           # Створення VPC, підмереж, Internet Gateway
│   │   ├── routes.tf        # Налаштування маршрутизації
│   │   ├── variables.tf     # Змінні для VPC
│   │   └── outputs.tf
│   ├── ecr/                 # Модуль для ECR
│   │   ├── ecr.tf           # Створення ECR репозиторію
│   │   ├── variables.tf     # Змінні для ECR
│   │   └── outputs.tf       # Виведення URL репозиторію
│   │
│   ├── eks/                 # Модуль для Kubernetes кластера
│   │   ├── eks.tf           # Створення кластера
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
│       └── values.yaml     # ConfigMap зі змінними середовища
```

## Архітектура та компоненти Helm-чарту

Чарт розташований за шляхом `charts/django-app/` і містить:

- `Chart.yaml` — метадані чарту (`name: django-app`, версія чарту та
  застосунку).
- `values.yaml` — конфігурація за замовчуванням:
  - `image` — репозиторій в ECR, тег образу (`latest`) та політика завантаження
    (`IfNotPresent`).
  - `service` — сервіс типу `LoadBalancer` (порт `80` назовні, `8000` у
    контейнер).
  - `autoscaler` — налаштування `HorizontalPodAutoscaler` (`minReplicas: 2`,
    `maxReplicas: 6`, цільове завантаження CPU `70%`).
  - `resources` — запити (`requests`) та обмеження (`limits`) для CPU і пам'яті.
  - `config` — змінні середовища для `ConfigMap`.
- `templates/deployment.yaml` — `Deployment` із образом Django,
  лімітами/запитами ресурсів та підключенням змінних із `ConfigMap` через
  `envFrom`.
- `templates/service.yaml` — `Service` типу `LoadBalancer` для зовнішнього
  доступу до подів.
- `templates/configmap.yaml` — `ConfigMap` зі змінними середовища з
  `values.config`.
- `templates/hpa.yaml` — `HorizontalPodAutoscaler` (`autoscaling/v2`) для
  автоматичного масштабування подів від 2 до 6 при перевищенні 70% CPU.

## Підготовка та перевірка чарту

1. Перевірка синтаксису та структури Helm-чарту:

```powershell
helm lint .\charts\django-app
```

2. Попередній рендер маніфестів:

```powershell
helm template my-django .\charts\django-app
```

## Розгортання в Amazon EKS

Переконайтеся, що `kubectl` налаштований на кластер `eks-cluster-demo` у регіоні
`eu-north-1`.

1. Встановлення або оновлення релізу через Helm:

```powershell
helm upgrade --install my-django .\charts\django-app
```

2. Встановлення `metrics-server` (потрібен для збору метрик CPU та роботи HPA):

```powershell
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
```

## Перевірка та оцінка працездатності

Перевірити стан вузлів, релізу та створених об'єктів Kubernetes:

```powershell
kubectl get nodes
helm list
kubectl get deploy,svc,cm,hpa,pods
```

Результат виконання:

![Результат виконання](./pic/complete1.jpg)

Перевірити метрики ресурсів подів та стан автоскейлера:

```powershell
kubectl top pods
kubectl get hpa
```

Результат виконання:

![Результат виконання](./pic/complete2.jpg)

Критерії коректної роботи:

- Вузли кластера в стані `Ready`, реліз `my-django` має статус `deployed`.
- Поди `my-django-django-*` запущені (`Running`, `READY 1/1`, без
  `CrashLoopBackOff` або `OOMKilled`).
- `Service` має тип `LoadBalancer` і після ініціалізації отримує зовнішню адресу
  (`EXTERNAL-IP` / DNS-імені балансувальника у виводі `kubectl get svc`), за
  якою застосунок доступний через порт `80`.
- `ConfigMap` створений і підключений до `Deployment` через `envFrom`.
- `HPA` (`my-django-hpa`) показує `MINPODS: 2`, `MAXPODS: 6` і цільове значення
  CPU `70%` (після запуску `metrics-server` у колонці `TARGETS` з'являється
  поточне завантаження CPU замість `<unknown>`).

## Очищення ресурсів (за потреби)

Видалення Helm-релізу з кластера:

```powershell
helm uninstall my-django
```

Інфраструктура EKS, VPC та ECR керується через Terraform у відповідних модулях
проєкту.
