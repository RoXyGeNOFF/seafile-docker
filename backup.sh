#!/usr/bin/env bash
# Архив базы, файлов и .env. Seafile при этом продолжает работать.
# Использование: sudo ./backup.sh [каталог]     KEEP_DAYS=14 — сколько хранить
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
env_get() { sed -n "s/^$1=//p" .env; }

DATA_DIR=$(env_get DATA_DIR)
OUT_DIR=${1:-$DATA_DIR/backups}
[ -r "$DATA_DIR/seafile" ] || { echo "Нет доступа к $DATA_DIR, запустите через sudo" >&2; exit 1; }

umask 077
mkdir -p "$OUT_DIR"
WORK=$(mktemp -d "$OUT_DIR/.tmp.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

# Сначала база, потом файлы: лишние файлы в архиве безвредны,
# а ссылки из базы на отсутствующие файлы — это потеря данных
docker compose exec -T db sh -c 'exec mariadb-dump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --databases ccnet_db seafile_db seahub_db' > "$WORK/databases.sql"
tail -n 1 "$WORK/databases.sql" | grep -q 'Dump completed' || { echo "Дамп базы неполный" >&2; exit 1; }
cp .env "$WORK/env"

NAME=seafile-$(date +%Y%m%d-%H%M%S).tar.gz
# Код 1 у tar означает «файл изменился во время чтения», для работающего сервера это нормально
tar -czf "$WORK/$NAME" --exclude=seafile/logs -C "$WORK" databases.sql env -C "$DATA_DIR" seafile || [ $? -eq 1 ]
mv "$WORK/$NAME" "$OUT_DIR/$NAME"
find "$OUT_DIR" -maxdepth 1 -name 'seafile-*.tar.gz' -mtime "+${KEEP_DAYS:-14}" -delete
echo "$OUT_DIR/$NAME"
