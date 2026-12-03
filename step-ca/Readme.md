# Step CA в Docker

Проект запускает `step-ca` в Docker Compose как внутренний центр сертификации (CA) с поддержкой ACME.

## Что делает проект

- запускает `smallstep/step-ca` в Docker-контейнере;
- подключает контейнер к внешней Docker-сети;
- назначает контейнеру статический IP;
- публикует HTTPS-порт step-ca на IP Docker-хоста;
- включает удалённое управление и встроенный ACME provisioner;
- сохраняет ключи, конфигурацию и сертификаты в именованном Docker-томе.

## Файлы

```text
step-ca/
├── .env-example
├── .env
├── docker-compose.yaml
├── up.sh
├── down.sh
├── setup-client.sh
└── Readme.md
```

Файлы `.env` и данные Docker-тома не являются исходниками конфигурации и должны храниться отдельно от публичного репозитория.

## Требования

- Docker Engine;
- Docker Compose v2;
- внешний адрес хоста `10.10.0.254`, если используется конфигурация по умолчанию;
- доступный статический IP контейнера в подсети внешней Docker-сети;
- доступные имена DNS для клиентов.

Compose-привязка порта находится в `docker-compose.yaml`:

```yaml
ports:
  - 10.10.0.254:9000:9000
```

Адрес хоста должен быть назначен на интерфейсе Docker-хоста. Для другого адреса измените его в compose-файле.

## Настройка

Создайте конфигурацию из примера:

```bash
cp .env-example .env
chmod 600 .env
```

Минимальный пример:

```env
STEPCA_VERSION=0.30.2
DOCKER_STEPCA_INIT_NAME="HomeLab CA"
DOCKER_STEPCA_INIT_DNS_NAMES=ca.int.devhomelab.site,localhost
DOCKER_STEPCA_INIT_REMOTE_MANAGEMENT=true
DOCKER_STEPCA_INIT_ACME=true
DOCKER_STEPCA_INIT_PASSWORD="replace-with-a-strong-password"

DOCKER_NETWORK=proxy
DOCKER_CONTAINER_NAME=step-ca
DOCKER_CONTAINER_IP=192.168.200.254
DOCKER_VOLUME_NAME=step-ca-data
ROOT_CA_CERT_PATH=/tmp/root_ca.crt
```

Сгенерируйте случайный пароль для первичной инициализации:

```bash
openssl rand -hex 32
```

Скопируйте результат в `.env` вместо `replace-with-a-strong-password`. Команда выдаёт 32 случайных байта в шестнадцатеричном виде (64 символа).

### Параметры `.env`

- `STEPCA_VERSION` — версия образа `smallstep/step-ca`;
- `DOCKER_STEPCA_INIT_NAME` — имя CA;
- `DOCKER_STEPCA_INIT_DNS_NAMES` — DNS-имена и localhost через запятую;
- `DOCKER_STEPCA_INIT_REMOTE_MANAGEMENT` — удалённое управление (`true` или `false`);
- `DOCKER_STEPCA_INIT_ACME` — создание ACME provisioner (`true` или `false`);
- `DOCKER_STEPCA_INIT_PASSWORD` — пароль для первичной инициализации;
- `DOCKER_NETWORK` — имя существующей внешней Docker-сети;
- `DOCKER_CONTAINER_NAME` — имя контейнера;
- `DOCKER_CONTAINER_IP` — свободный статический IPv4 адрес контейнера во внешней сети;
- `DOCKER_VOLUME_NAME` — имя Docker-тома для постоянных данных;
- `ROOT_CA_CERT_PATH` — временный путь для корневого сертификата при удалении.

Файл `.env` исключён из Git и содержит секреты. Не используйте пароль из `.env-example` в рабочей системе.

## Подготовка сети

Для конфигурации по умолчанию создайте внешнюю сеть и выберите адреса в соответствии с подсетью сети:

```bash
docker network inspect proxy >/dev/null 2>&1 \
  || docker network create proxy
```

Если сеть уже существует с другой подсетью, проверьте её адресный диапазон:

```bash
docker network inspect proxy --format '{{range .IPAM.Config}}{{println .Subnet}}{{end}}'
```

Значение `DOCKER_CONTAINER_IP` должно находиться в этой подсети и не использоваться другим контейнером.

## Запуск

Запустите скрипт из каталога проекта:

```bash
./up.sh
```

Скрипт:

1. проверяет наличие `.env`;
2. загружает переменные окружения;
3. проверяет пароль и Docker-сеть;
4. запускает контейнер, если он ещё не запущен;
5. ожидает, пока CA станет доступен;
6. выводит SHA-отпечаток корневого сертификата.

Сохраните отпечаток: он необходим для безопасной установки клиентов.

После запуска проверьте состояние и логи:

```bash
docker compose ps
docker compose logs --tail=100 step-ca
docker inspect --format '{{json .State.Health}}' step-ca
```

Внутри Docker-сети и при настроенном DNS CA доступен по адресу:

```text
https://<имя-CA>:9000
```

Например:

```bash
curl -k https://ca.int.devhomelab.site:9000/health
```

Параметр `-k` нужен только до установки корневого сертификата в доверенное хранилище.

## Подключение клиента

На клиентской машине запустите скрипт от пользователя с правом sudo:

```bash
sudo ./setup-client.sh \
  https://<имя-CA>:9000 \
  <отпечаток-корневого-сертификата>
```

Можно передать параметры через переменные окружения:

```bash
sudo STEPCA_URL=https://<имя-CA>:9000 \
  STEPCA_FINGERPRINT=<отпечаток> \
  ./setup-client.sh
```

Скрипт:

- устанавливает `step` CLI на amd64 или arm64;
- выполняет bootstrap от имени пользователя, который вызвал sudo;
- проверяет CA по отпечатку;
- устанавливает корневой сертификат в системное доверенное хранилище;
- выполняет проверку здоровья CA.

Клиент должен иметь DNS-доступ к одному из имён из `DOCKER_STEPCA_INIT_DNS_NAMES`.

## Базовые команды step CLI

После установки `step` CLI и bootstrap на клиенте команды используют сохранённые настройки CA:

```bash
step version
step ca health
```

Если bootstrap ещё не выполнялся, привяжите CLI к CA, сверив отпечаток с тем, который вывел `./up.sh`:

```bash
step ca bootstrap \
  --ca-url https://<имя-CA>:9000 \
  --fingerprint <отпечаток-корневого-сертификата>
```

Получить корневой сертификат и посмотреть его отпечаток или содержимое:

```bash
step ca root root_ca.crt
step certificate fingerprint root_ca.crt
step certificate inspect root_ca.crt
```

Выпустить сертификат для сервиса можно командой `step ca certificate`. Укажите существующий на CA provisioner и имя сервиса; для provisioner, требующего аутентификацию, CLI запросит необходимые данные:

```bash
step ca certificate service.int.devhomelab.site \
  service.crt service.key \
  --san service.int.devhomelab.site \
  --provisioner <имя-provisioner>
```

Проверить выданный сертификат:

```bash
step certificate inspect service.crt
```

Для ACME-сценариев используйте ACME-клиент, настроенный на directory CA по адресу `https://<имя-CA>:9000/acme/acme/directory` (для provisioner `acme`, включённого в конфигурации проекта).

## Обновление

```bash
docker compose pull
docker compose up -d
```

После изменения образа или переменных окружения выполните проверку состояния:

```bash
docker compose ps
docker inspect --format '{{json .State.Health}}' step-ca
```

Для остановки контейнера сохраните данные:

```bash
docker compose down
```

## Удаление с уничтожением данных

Скрипт `down.sh` останавливает контейнер, удаляет Docker-том с ключами и конфигурацией, а также удаляет `ROOT_CA_CERT_PATH`:

```bash
sudo ./down.sh
```

Удаление необратимо без резервной копии. Не запускайте этот скрипт, если требуется сохранить ключи или историю CA.

## Устранение неполадок

### Сеть отсутствует

```bash
docker network inspect proxy
docker network create proxy
```

Имя сети должно совпадать с `DOCKER_NETWORK`.

### Контейнер не запускается из-за адреса

Проверьте подсеть внешней сети и занятые адреса:

```bash
docker network inspect proxy
docker compose config
```

Затем установите свободный IP в `DOCKER_CONTAINER_IP`.

### Порт недоступен с хоста

Проверьте адреса интерфейсов Docker-хоста:

```bash
ip -4 -o addr show
```

Адрес в строке `ports` compose-файла должен быть назначен на интерфейсе хоста.

### Клиент не доверяет сертификату

Повторно проверьте CA с актуальным отпечатком:

```bash
step ca health --ca-url https://<имя-CA>:9000
```

Не используйте параметр `-k` для клиентских запросов после установки корневого сертификата.

## Безопасность

- ограничьте доступ к порту `9000`;
- используйте надёжный уникальный `DOCKER_STEPCA_INIT_PASSWORD`;
- не публикуйте `.env` и отпечаток вместе с паролем;
- сделайте резервную копию Docker-тома перед обновлением или удалением;
- используйте фиксированную версию образа вместо `latest` в production;
- используйте доверенные DNS-имена в `DOCKER_STEPCA_INIT_DNS_NAMES`.
