# Traefik

Traefik используется как reverse proxy и клиент ACME для получения сертификатов у отдельного private CA `step-ca`.

Проект рассчитан на внутреннюю сеть homelab и домены вида `*.int.devhomelab.site`.

## Что делает стек

- принимает HTTP и HTTPS на портах `80` и `443`;
- перенаправляет HTTP-запросы на HTTPS;
- получает сертификаты через ACME DNS-01;
- публикует DNS-изменения через RFC2136 на локальном nameserver;
- предоставляет dashboard Traefik по HTTPS;
- экспортирует метрики Prometheus на `127.0.0.1:8082`.

## Архитектура

```text
LAN
 │
 ├── Traefik :80, :443
 │     ├── HTTP -> HTTPS
 │     ├── ACME DNS-01 через RFC2136
 │     └── Docker provider для маршрутов и сертификатов
 │
 └── external Docker network: proxy
       └── step-ca в отдельном Docker-стеке
```

Контейнеры `step-ca` и Traefik должны находиться в одной внешней Docker-сети.

## Файлы

```text
traefik-stepca/
├── .env-example
├── .env
├── acme/
│   └── acme.json
├── config/
│   ├── root_ca.crt
│   ├── traefik.yml
│   └── traefik.yml.tpl
├── docker-compose.yaml
├── up.sh
└── README.md
```

`config/traefik.yml` создаётся автоматически из шаблона `config/traefik.yml.tpl`.

## Требования

- Docker Engine;
- Docker Compose v2;
- запущенный и здоровый контейнер `step-ca`;
- внешняя Docker-сеть `proxy` или другое имя из `.env`;
- gettext `envsubst`;
- назначенный на одном из интерфейсах адрес `TRAEFIK_BIND_IP`;
- работающий DNS-сервер с поддержкой RFC2136.

На Debian/Ubuntu `envsubst` устанавливается вместе с пакетом `gettext`:

```bash
apt install gettext
```

## Настройка

Скопируйте пример конфигурации:

```bash
cp .env-example .env
chmod 600 .env
```

Минимально необходимые параметры `.env`:

```env
DOCKER_NETWORK=proxy

TRAEFIK_VERSION=latest
TRAEFIK_CONTAINER_NAME=traefik
TRAEFIK_STATIC_IP=192.168.200.253
TRAEFIK_BIND_IP=10.10.0.254

STEPCA_CONTAINER_NAME=step-ca
STEPCA_URL=https://ca.int.devhomelab.site

NAMESERVER_ADDRESS=10.10.0.254
TSIG_SECRET=your-tsig-secret
```

### Параметры

- `DOCKER_NETWORK` — внешняя Docker-сеть, к которой подключён `step-ca`;
- `TRAEFIK_VERSION` — тег образа Traefik;
- `TRAEFIK_CONTAINER_NAME` — имя контейнера Traefik;
- `TRAEFIK_STATIC_IP` — адрес контейнера во внешней сети;
- `TRAEFIK_BIND_IP` — локальный IPv4-адрес хоста для портов `80` и `443`;
- `STEPCA_CONTAINER_NAME` — имя контейнера `step-ca`, из которого копируется корневой сертификат;
- `STEPCA_URL` — базовый адрес step-ca с внешней стороны Traefik;
- `NAMESERVER_ADDRESS` — адрес DNS-сервера для RFC2136;
- `TSIG_SECRET` — секрет ключа TSIG для обновления DNS-записей.

Адрес из `TRAEFIK_BIND_IP` должен быть назначен на интерфейс хоста. Значение по умолчанию `0.0.0.0` слушает все интерфейсы.

## Подготовка сети и step-ca

Создайте внешнюю сеть:

```bash
docker network create proxy
```

Запустите и проверьте отдельный стек `step-ca`:

```bash
cd ../step-ca
./up.sh
docker inspect --format '{{json .State.Health}}' step-ca
```

Имя контейнера и сеть в стеке должны соответствовать `.env` этого проекта.

## Запуск

Скрипт запуска выполняет следующие действия:

1. проверяет root-доступ и наличие `.env`;
2. устанавливает права `600` на `.env`;
3. проверяет Docker-сеть и адрес `TRAEFIK_BIND_IP`;
4. проверяет, что `step-ca` запущен и healthy;
5. копирует корневой сертификат CA в `config/root_ca.crt`;
6. рендерит `config/traefik.yml`;
7. создаёт `acme/acme.json` с правами `600`;
8. запускает Traefik через Docker Compose.

Запуск выполняется от root:

```bash
sudo ./up.sh
```

## Проверка

```bash
docker compose ps
docker compose logs --tail=100 traefik
docker inspect --format '{{json .State.Health}}' traefik
```

Эндпоинты:

- dashboard: `https://dashboard.int.devhomelab.site`;
- метрики: `http://127.0.0.1:8082/metrics`;
- ping/healthcheck контейнера: Traefik healthcheck endpoint.

Dashboard защищён Basic Auth. Учётные данные задаются в label сервиса `dashboard-auth`.

## Повторный запуск и обновление

После изменения `.env` или шаблона выполните:

```bash
sudo ./up.sh
```

Для обновления образа и ручного перезапуска можно использовать:

```bash
docker compose pull
docker compose up -d --wait --wait-timeout 120
```

Остановка:

```bash
docker compose down
```

## Устранение неполадок

### Сеть отсутствует

```bash
docker network inspect proxy
docker network create proxy
```

Имя сети должно совпадать с `DOCKER_NETWORK` в `.env`.

### step-ca не healthy

Проверьте сначала отдельный стек:

```bash
docker inspect --format '{{json .State.Health}}' step-ca
docker logs --tail=100 step-ca
```

Имя контейнера и его состояние должны соответствовать `STEPCA_CONTAINER_NAME` в `.env`.

### Адрес bind не назначен

Проверьте адреса интерфейсов:

```bash
ip -4 -o addr show
```

Затем установите реальный адрес хоста в `TRAEFIK_BIND_IP`.

### ACME сертификат не создаётся

Проверьте:

- доступность `STEPCA_URL:9000/acme/acme/directory`;
- работоспособность DNS-сервера на `NAMESERVER_ADDRESS:53`;
- корректность `TSIG_SECRET`;
- права и содержимое `acme/acme.json`;
- логи Traefik:

```bash
docker compose logs --tail=200 traefik
```

## Безопасность

- `.env` должен иметь права `600`;
- `acme/acme.json` должен иметь права `600`;
- Docker socket монтируется в Traefik только для чтения;
- dashboard защищён Basic Auth;
- не публикуйте dashboard или CA наружу без дополнительных ограничений;
- используйте фиксированные версии образов вместо `latest` для production;
- для генерации нового Basic Auth hash используйте `htpasswd`, а не храните пароль в открытом виде.
