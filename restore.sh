#!/usr/bin/env bash
# Восстановление из архива backup.sh, в том числе на новом сервере.
# Текущие данные не удаляются, а переименовываются.
# Использование: sudo ./restore.sh архив.tar.gz
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[ -f "${1:-}" ] || { echo "Использование: $0 архив.tar.gz" >&2; exit 1; }
ARCHIVE=$(readlink -f "$1")

ENV=$(tar -xzOf "$ARCHIVE" env)
DATA_DIR=$(sed -n 's/^DATA_DIR=//p' <<<"$ENV")
[ -n "$DATA_DIR" ] || { echo "В архиве нет .env, это не архив backup.sh" >&2; exit 1; }

STAMP=$(date +%Y%m%d-%H%M%S)
if [ -f .env ]; then docker compose down; cp -p .env ".env.before-restore-$STAMP"; fi
for d in seafile mysql; do
  if [ -d "$DATA_DIR/$d" ]; then mv "$DATA_DIR/$d" "$DATA_DIR/$d.before-restore-$STAMP"; fi
done

(umask 077; printf '%s\n' "$ENV" > .env)
mkdir -p "$DATA_DIR"
tar -xzf "$ARCHIVE" -C "$DATA_DIR" seafile

docker compose up -d --wait db
tar -xzOf "$ARCHIVE" databases.sql | docker compose exec -T db sh -c 'exec mariadb -uroot -p"$MYSQL_ROOT_PASSWORD"'
# Пользователь базы хранится вне трёх баз Seafile, поэтому в дамп не входит
docker compose exec -T db sh -c 'exec mariadb -uroot -p"$MYSQL_ROOT_PASSWORD"' <<SQL
CREATE USER IF NOT EXISTS 'seafile'@'%' IDENTIFIED BY '$(sed -n 's/^SEAFILE_DB_PASSWORD=//p' .env)';
GRANT ALL ON ccnet_db.* TO 'seafile'@'%';
GRANT ALL ON seafile_db.* TO 'seafile'@'%';
GRANT ALL ON seahub_db.* TO 'seafile'@'%';
SQL
./install.sh
echo "Прежние данные: $DATA_DIR/*.before-restore-$STAMP"
