#!/usr/bin/env bash

set -euo pipefail

IMAGE="${1:?Docker image required}"
PROJECT="foodexpress-ci-${BUILD_NUMBER:-manual}-$$"
WORKDIR="$(mktemp -d)"

cleanup() {
    docker compose \
      --project-name "$PROJECT" \
      --env-file "$WORKDIR/.env" \
      -f "$WORKDIR/compose.yaml" \
      down -v --remove-orphans || true

    rm -rf "$WORKDIR"
}

umask 077

cat > "$WORKDIR/.env" <<ENV
APP_IMAGE=$IMAGE
MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)
DB_PASSWORD=$(openssl rand -hex 24)
JWT_SECRET=$(openssl rand -hex 32)
ENV

cp schema.sql "$WORKDIR/schema.sql"
chmod 644 "$WORKDIR/schema.sql"

cat > "$WORKDIR/compose.yaml" <<'YAML'
services:
  mysql:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD}
      MYSQL_DATABASE: foodexpress
      MYSQL_USER: foodexpress
      MYSQL_PASSWORD: ${DB_PASSWORD}
    volumes:
      - mysql_data:/var/lib/mysql
      - ./schema.sql:/docker-entrypoint-initdb.d/01-schema.sql:ro
    healthcheck:
      test:
        - CMD-SHELL
        - 'MYSQL_PWD="$$MYSQL_PASSWORD" mysql -h 127.0.0.1 -u "$$MYSQL_USER" "$$MYSQL_DATABASE" -e "SELECT 1"'
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 30s

  app:
    image: ${APP_IMAGE}
    ports:
      - "127.0.0.1::3000"
    environment:
      PORT: 3000
      DB_HOST: mysql
      DB_PORT: 3306
      DB_USER: foodexpress
      DB_PASSWORD: ${DB_PASSWORD}
      DB_NAME: foodexpress
      JWT_SECRET: ${JWT_SECRET}
    depends_on:
      mysql:
        condition: service_healthy

volumes:
  mysql_data:
YAML

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

compose() {
    docker compose \
      --project-name "$PROJECT" \
      --env-file "$WORKDIR/.env" \
      -f "$WORKDIR/compose.yaml" "$@"
}

echo "===== STARTING SMOKE TEST ====="

if ! compose up -d --wait --wait-timeout 180; then
    compose logs --tail=80 app
    exit 1
fi

BASE_URL="http://$(compose port app 3000)"

echo "===== HEALTH TEST ====="
curl -fsS "$BASE_URL/health" |
    jq -e '.ok == true'

echo "===== RESTAURANTS TEST ====="
curl -fsS "$BASE_URL/api/restaurants" |
    jq -e 'length == 4'

echo "===== MENU TEST ====="
curl -fsS "$BASE_URL/api/menu" |
    jq -e 'length == 10'

echo "===== UTF-8 TEST ====="
curl -fsS "$BASE_URL/api/restaurants" |
    jq -e 'any(.[]; .id == 1 and .emoji == "🍛")'

echo "===== FRONTEND TEST ====="
HTTP_CODE="$(curl -fsS -o /dev/null \
    -w '%{http_code}' "$BASE_URL/")"

test "$HTTP_CODE" = "200"

echo "===== STATIC ASSETS TEST ====="
curl -fsS "$BASE_URL/style.css" -o /dev/null
curl -fsS "$BASE_URL/app.js" -o /dev/null

echo "===== ALL SMOKE TESTS PASSED ====="
