#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

[ -f .env ] || { echo "Please create the .env file"; exit 1; }
set -a; source .env; set +a

: "${DOCKER_STEPCA_INIT_PASSWORD:?Set DOCKER_STEPCA_INIT_PASSWORD in .env}"

docker network inspect "${DOCKER_NETWORK}" >/dev/null 2>&1 \
  || { echo "Create docker network ${DOCKER_NETWORK} first"; exit 1; }

if docker ps --format '{{.Names}}' | grep -qx "${DOCKER_CONTAINER_NAME}"; then
  echo "Container ${DOCKER_CONTAINER_NAME} already running, skipping start"
else
  docker compose up -d
fi

echo "Waiting for ${DOCKER_CONTAINER_NAME}..."
for i in $(seq 1 30); do
  curl -ksf "https://${DOCKER_CONTAINER_IP}:9000/health" >/dev/null && break
  [ "$i" -eq 30 ] && { echo "CA did not become healthy"; docker compose logs --tail 30; exit 1; }
  sleep 2
done

FP=$(docker exec "${DOCKER_CONTAINER_NAME}" step certificate fingerprint /home/step/certs/root_ca.crt)
echo "CA is healthy"
echo "Root fingerprint: ${FP}"