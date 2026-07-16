#!/usr/bin/env bash
set -euo pipefail

BOLD=$(tput bold || true); GREEN=$(tput setaf 2 || true); YELLOW=$(tput setaf 3 || true); RESET=$(tput sgr0 || true)

require() { command -v "$1" >/dev/null 2>&1 || { echo "❌ Требуется $1"; exit 1; }; }
require docker
require openssl

read -rp "Домен (например, seafile.example.com): " DOMAIN
read -rp "Email для Let's Encrypt: " EMAIL
read -rp "Admin email [admin@${DOMAIN}]: " ADMIN_EMAIL; ADMIN_EMAIL=${ADMIN_EMAIL:-admin@${DOMAIN}}
read -rsp "Admin пароль (пусто = автоген): " ADMIN_PASS; echo; [ -z "$ADMIN_PASS" ] && ADMIN_PASS=$(openssl rand -base64 12)
read -rp "HTTP порт [80]: " HTTP_PORT; HTTP_PORT=${HTTP_PORT:-80}
read -rp "HTTPS порт [443]: " HTTPS_PORT; HTTPS_PORT=${HTTPS_PORT:-443}
read -rp "Каталог данных [/opt/seafile-data]: " DATA_DIR; DATA_DIR=${DATA_DIR:-/opt/seafile-data}

MYSQL_ROOT_PASSWORD=$(openssl rand -base64 18)
SEAFILE_DB_PASSWORD=$(openssl rand -base64 18)
REDIS_PASSWORD=$(openssl rand -base64 18)
JWT_KEY=$(openssl rand -hex 40)

mkdir -p "${DATA_DIR}/seafile" "${DATA_DIR}/mysql" "./certbot/conf" "./certbot/www" "./nginx/templates"

# .env содержит root-пароль БД, пароль Redis и JWT-ключ — только для владельца
umask 077
cat > .env <<EOF
SEAFILE_VOLUME=${DATA_DIR}/seafile
SEAFILE_MYSQL_VOLUME=${DATA_DIR}/mysql

MYSQL_ROOT_PASSWORD=${MYSQL_ROOT_PASSWORD}
SEAFILE_DB_PASSWORD=${SEAFILE_DB_PASSWORD}
REDIS_PASSWORD=${REDIS_PASSWORD}
JWT_PRIVATE_KEY=${JWT_KEY}

SEAFILE_SERVER_HOSTNAME=${DOMAIN}
SEAFILE_SERVER_PROTOCOL=https
TIME_ZONE=UTC
INIT_SEAFILE_ADMIN_EMAIL=${ADMIN_EMAIL}
INIT_SEAFILE_ADMIN_PASSWORD=${ADMIN_PASS}

HTTP_PORT=${HTTP_PORT}
HTTPS_PORT=${HTTPS_PORT}
LETSENCRYPT_EMAIL=${EMAIL}
EOF

docker compose pull

# сертификата ещё нет: SSL-конфиг не запустится, поэтому сначала поднимаем nginx
# с временным HTTP-конфигом только под ACME-валидацию
cp ./nginx/acme-bootstrap.conf.template ./nginx/templates/default.conf.template
docker compose up -d nginx

# --entrypoint обязателен: у сервиса certbot в compose свой entrypoint с циклом renew
if ! docker compose run --rm --entrypoint certbot certbot certonly \
  --webroot -w /var/www/certbot -d "${DOMAIN}" --email "${EMAIL}" --agree-tos --no-eff-email; then
  echo "${YELLOW}Не удалось выпустить сертификат Let's Encrypt для ${DOMAIN}.${RESET}"
  echo "Проверьте, что домен указывает на этот сервер и порт ${HTTP_PORT} доступен снаружи, затем запустите install.sh заново."
  docker compose down
  exit 1
fi

# сертификат есть — подкладываем полный конфиг (restart, а не reload: шаблон
# разворачивается в конфиг только на старте контейнера) и поднимаем остальное
cp ./nginx/seafile.conf.template ./nginx/templates/default.conf.template
docker compose up -d
docker compose restart nginx

echo -e "\n${GREEN}${BOLD}Seafile (production) поднят.${RESET} Откройте: https://${DOMAIN}/"
echo "Admin: ${ADMIN_EMAIL}"
echo "Pass:  ${ADMIN_PASS}"
echo "${YELLOW}Пароль показан один раз — сохраните его и очистите скроллбэк терминала.${RESET}"

# Показать QR картинкой
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"${ROOT_DIR}/scripts/show_image.sh" "${ROOT_DIR}/assets/donate_qr.png" "USDT (TRC20): TDb2rmYkYGoX2o322JmPR12oAUJbkgtaWg"
