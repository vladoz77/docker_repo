#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

[ "$EUID" -eq 0 ] || { echo "Please run as root"; exit 1; }
[ -f .env ] || { echo "Please create the .env file"; exit 1; }
chmod 600 .env

set -a; source .env; set +a
: "${NAMESERVER_ADDRESS:?}" "${TSIG_SECRET:?}" "${STEPCA_CONTAINER_NAME:?}" "${DOCKER_NETWORK:?}"

docker network inspect "${DOCKER_NETWORK}" >/dev/null 2>&1 \
  || { echo "Создай сеть ${DOCKER_NETWORK}"; exit 1; }

if [ "${TRAEFIK_BIND_IP:-0.0.0.0}" != "0.0.0.0" ] && \
   ! ip -4 -o addr show | grep -qF " ${TRAEFIK_BIND_IP}/"; then
  echo "Адрес ${TRAEFIK_BIND_IP} не назначен ни на один интерфейс"; exit 1
fi

# CA должен быть запущен и здоров (его стек стартует отдельно)
[ "$(docker inspect -f '{{.State.Health.Status}}' "${STEPCA_CONTAINER_NAME}" 2>/dev/null)" = healthy ] \
  || { echo "${STEPCA_CONTAINER_NAME} не healthy: сначала запусти стек CA"; exit 1; }

# Корень CA -> config/ (читается Traefik как /etc/traefik/root_ca.crt)
docker exec "${STEPCA_CONTAINER_NAME}" cat /home/step/certs/root_ca.crt > config/root_ca.crt

# Рендер конфига
command -v envsubst >/dev/null || { echo "dnf install gettext"; exit 1; }
envsubst '${NAMESERVER_ADDRESS}' < config/traefik.yml.tpl > config/traefik.yml

mkdir -p acme && touch acme/acme.json && chmod 600 acme/acme.json

docker compose up -d --wait --wait-timeout 120
echo "Traefik запущен"