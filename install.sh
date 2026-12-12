#!/usr/bin/env bash
# Установка Seafile. Повторный запуск применяет .env и ничего не генерирует заново.
#
# Без вопросов: sudo MODE=lan-https HOST=192.168.1.10 ADMIN_EMAIL=me@example.com ./install.sh
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

die() { echo "Ошибка: $*" >&2; exit 1; }
secret() { openssl rand -hex "$1"; }
# ask <переменная> <вопрос> [по умолчанию]: спрашивает, только если значение не задано
ask() {
  local answer=""
  [ -n "${!1:-}" ] && return
  if [ -t 0 ]; then read -rp "$2${3:+ [$3]}: " answer; fi
  answer=${answer:-${3:-}}
  [ -n "$answer" ] || die "не задано: $1"
  printf -v "$1" '%s' "$answer"
}

docker compose version >/dev/null 2>&1 || die "нужен Docker с плагином Compose v2: https://docs.docker.com/engine/install/"
command -v openssl >/dev/null || die "нужен openssl"

if [ ! -f .env ]; then
  if [ -z "${MODE:-}" ] && [ -t 0 ]; then
    echo "Как будете открывать Seafile?"
    echo "  1) по домену из интернета, сертификат Let's Encrypt"
    echo "  2) в локальной сети по HTTPS, самоподписанный сертификат"
    echo "  3) в локальной сети по HTTP, без шифрования"
    read -rp "Вариант [2]: " n
    case "${n:-2}" in 1) MODE=domain ;; 2) MODE=lan-https ;; 3) MODE=lan-http ;; esac
  fi

  COMPOSE_FILES=compose.yml; PROTO=https; CADDY_PORT=443; TLS=""
  case "${MODE:-}" in
    domain)
      ask HOST "Домен, уже направленный на этот сервер"
      PORT=443; COMPOSE_FILES=compose.yml:compose.domain.yml ;;
    lan-https)
      ask HOST "IP или имя сервера" "$(hostname -I 2>/dev/null | cut -d' ' -f1)"
      ask PORT "Порт" 443; TLS="tls internal" ;;
    lan-http)
      ask HOST "IP или имя сервера" "$(hostname -I 2>/dev/null | cut -d' ' -f1)"
      ask PORT "Порт" 80; PROTO=http; CADDY_PORT=80 ;;
    *) die "MODE должен быть domain, lan-https или lan-http" ;;
  esac
  [[ "$HOST" =~ ^[A-Za-z0-9.-]+$ ]] || die "адрес без http:// и порта, например 192.168.1.10"
  [[ "$PORT" =~ ^[0-9]+$ ]] || die "порт должен быть числом"
  ask ADMIN_EMAIL "Email администратора"
  ask DATA_DIR "Каталог данных" /opt/seafile-data
  [[ "$DATA_DIR" = /* ]] || die "каталог данных нужен полным путём"
  # Новые пароли к старой базе не подойдут
  [ ! -d "$DATA_DIR/mysql" ] || die "в $DATA_DIR уже есть база. Верните её .env или выберите другой каталог"

  PUBLIC=$HOST
  if [ "$PORT" != 443 ] && [ "$PORT" != 80 ]; then PUBLIC=$HOST:$PORT; fi

  umask 077
  cat > .env <<EOF
COMPOSE_FILE=$COMPOSE_FILES
DATA_DIR=$DATA_DIR
PORT=$PORT
CADDY_PORT=$CADDY_PORT
SITE=$PROTO://$HOST
SITE_HOST=$HOST
TLS=$TLS
SEAFILE_SERVER_HOSTNAME=$PUBLIC
SEAFILE_SERVER_PROTOCOL=$PROTO
TIME_ZONE=${TIME_ZONE:-$(cat /etc/timezone 2>/dev/null || echo Etc/UTC)}
ADMIN_EMAIL=$ADMIN_EMAIL
ADMIN_PASSWORD=$(secret 10)
MYSQL_ROOT_PASSWORD=$(secret 24)
SEAFILE_DB_PASSWORD=$(secret 24)
REDIS_PASSWORD=$(secret 24)
JWT_PRIVATE_KEY=$(secret 32)
EOF
  umask 022
fi

env_get() { sed -n "s/^$1=//p" .env; }
docker compose up -d

echo "Жду запуска. Первый раз это занимает пару минут..."
for _ in $(seq 90); do
  if docker compose exec -T seafile curl -fsS -o /dev/null http://127.0.0.1/api2/ping/ 2>/dev/null; then READY=1; break; fi
  sleep 4
done
[ -n "${READY:-}" ] || { docker compose logs --tail 30 seafile >&2; die "Seafile не запустился, лог выше"; }

echo
echo "Готово: $(env_get SEAFILE_SERVER_PROTOCOL)://$(env_get SEAFILE_SERVER_HOSTNAME)"
echo "Логин:  $(env_get ADMIN_EMAIL)"
echo "Пароль: grep ADMIN_PASSWORD .env"
