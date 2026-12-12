#!/usr/bin/env bash
# e2e.sh upload  — войти, загрузить файл, скачать и сравнить
# e2e.sh verify  — войти и сверить файл, загруженный раньше
set -euo pipefail
cd "$(dirname "$0")/.."
env_get() { sed -n "s/^$1=//p" .env; }
URL=$(env_get SEAFILE_SERVER_PROTOCOL)://$(env_get SEAFILE_SERVER_HOSTNAME)
STATE=${STATE:-/tmp/seafile-e2e}; mkdir -p "$STATE"
c() { curl -ksS --fail-with-body --retry 5 --retry-all-errors "$@"; }

LOGIN=$(c --data-urlencode "username=$(env_get ADMIN_EMAIL)" --data-urlencode "password=$(env_get ADMIN_PASSWORD)" "$URL/api2/auth-token/")
AUTH="Authorization: Token $(jq -er .token <<<"$LOGIN")"
echo "ok  вход через API"

# Вход через форму: ловит ошибки CSRF за прокси и на нестандартном порту
PAGE=$(c -c "$STATE/jar" "$URL/accounts/login/")
CSRF=$(grep -oP "csrfmiddlewaretoken[^>]*value=[\"']\K[^\"']+" <<<"$PAGE" | head -1 || true)
[ -n "$CSRF" ] || CSRF=$(awk '/csrftoken/ {print $7}' "$STATE/jar")
CODE=$(curl -ksS -o /dev/null -w '%{http_code}' -b "$STATE/jar" -c "$STATE/jar" -e "$URL/accounts/login/" -H "Origin: $URL" \
  --data-urlencode "csrfmiddlewaretoken=$CSRF" --data-urlencode "login=$(env_get ADMIN_EMAIL)" \
  --data-urlencode "password=$(env_get ADMIN_PASSWORD)" "$URL/accounts/login/")
[ "$CODE" = 302 ] || { echo "вход через браузер: ответ $CODE" >&2; exit 1; }
echo "ok  вход через браузер"

if [ "$1" = upload ]; then
  head -c 5000000 /dev/urandom > "$STATE/file.bin"
  c -H "$AUTH" -d name=e2e "$URL/api2/repos/" | jq -er .repo_id > "$STATE/repo"
  LINK=$(c -H "$AUTH" "$URL/api2/repos/$(cat "$STATE/repo")/upload-link/?p=/" | jq -er .)
  [[ "$LINK" = "$URL"/* ]] || { echo "ссылка ведёт не туда: $LINK" >&2; exit 1; }
  c -H "$AUTH" -F "file=@$STATE/file.bin" -F parent_dir=/ "$LINK" >/dev/null
  echo "ok  загрузка"
fi
LINK=$(c -H "$AUTH" "$URL/api2/repos/$(cat "$STATE/repo")/file/?p=/file.bin&reuse=1" | jq -er .)
c "$LINK" | cmp - "$STATE/file.bin"
echo "ok  скачанный файл совпадает"
