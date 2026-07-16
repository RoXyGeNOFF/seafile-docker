# Seafile ALL-in-ONE (production + LAN)

Три bash-инсталлятора Seafile Community Edition 12 в Docker. Каждый вариант интерактивно
собирает `.env` и поднимает свой docker compose стек.

| Каталог | Для чего | Доступ |
|---|---|---|
| `production/` | публичный сервер, сертификат Let's Encrypt | `https://<домен>/` |
| `lan-ssl/` | локальная сеть, self-signed SSL | `https://<IP>/` (браузер будет ругаться на сертификат) |
| `lan-http/` | локальная сеть, без шифрования | `http://<IP>/` |

## Что ставится и каких версий

| Компонент | Версия | Где |
|---|---|---|
| Seafile CE | `seafileltd/seafile-mc:12.0.14` | все варианты |
| MariaDB | `mariadb:10.11` | все варианты |
| Redis | `redis:7` | production, lan-ssl |
| Memcached | `memcached:1.6-alpine` | lan-http |
| Nginx | `nginx:1.27` | production, lan-ssl |
| Certbot | `certbot/certbot:v4.0.0` | production |

Версии образов запинены намеренно: `docker compose pull` не должен незаметно принести
мажорный апгрейд Seafile с необратимой миграцией БД. Обновление — осознанная правка
compose-файла.

Elasticsearch в `production/docker-compose.yml` закомментирован: ветка 7.17 снята
с поддержки Elastic 15.01.2026, а полнотекстовый поиск в Seafile CE 12 всё равно
недоступен (это функция Pro-редакции).

## Требования

- Linux с Docker Engine и плагином `docker compose` v2 (`lan-http` использует `docker-compose` v1
  и при его отсутствии пробует поставить `docker.io`/`docker-compose` через `apt-get`);
- права root (каталог данных по умолчанию `/opt/seafile-data`, порты 80/443);
- `openssl` (production, lan-ssl);
- для `production` — домен, A-запись которого указывает на этот сервер, и открытый снаружи
  порт 80, иначе ACME-валидация не пройдёт.

## Быстрый старт

```bash
git clone https://github.com/RoXyGeNOFF/seafilefinal.git
cd seafilefinal/production   # или lan-ssl, или lan-http
chmod +x install.sh
./install.sh
```

Для `lan-http` первый запуск создаст `.env` из `.env.example` и остановится — впишите свои
значения и запустите скрипт ещё раз.

## Что делает скрипт по шагам

### production/install.sh
1. Проверяет наличие `docker` и `openssl`.
2. Спрашивает домен, email для Let's Encrypt, админский email и пароль (ввод пароля скрыт,
   пусто = автогенерация), порты HTTP/HTTPS, каталог данных.
3. Генерирует пароли MariaDB root, БД seafile, Redis и JWT-ключ (`openssl rand`).
4. Пишет `.env` под `umask 077`.
5. `docker compose pull`.
6. Поднимает nginx с временным HTTP-конфигом (`nginx/acme-bootstrap.conf.template`) —
   только `/.well-known/acme-challenge/`.
7. Выпускает сертификат: `docker compose run --rm --entrypoint certbot certbot certonly --webroot`.
   Если не удалось — стек гасится и скрипт завершается с ошибкой.
8. Подкладывает полный SSL-конфиг (`nginx/seafile.conf.template`), поднимает остальные сервисы
   и перезапускает nginx.
9. Печатает креды и донат-QR.

Сервис `certbot` остаётся в стеке и раз в 12 часов вызывает `certbot renew`.

### lan-ssl/install.sh
Спрашивает IP в LAN, админский email/пароль и каталог данных; генерирует пароли,
self-signed сертификат на 10 лет (`nginx/certs/`), пишет `.env` и поднимает стек.

### lan-http/install.sh
При отсутствии Docker/Compose ставит их через `apt-get`; требует заполненный `.env`
(с дефолтными паролями из `.env.example` не запустится); генерирует `docker-compose.yml`
рядом со скриптом и поднимает стек через `docker-compose up -d`.

## Переменные .env

`production` и `lan-ssl` пишут `.env` сами, править вручную обычно не нужно:

| Переменная | Смысл |
|---|---|
| `SEAFILE_VOLUME`, `SEAFILE_MYSQL_VOLUME` | каталоги данных Seafile и MariaDB на хосте |
| `MYSQL_ROOT_PASSWORD` | root-пароль MariaDB; он же идёт в `INIT_SEAFILE_MYSQL_ROOT_PASSWORD` для первичного создания трёх БД |
| `SEAFILE_DB_PASSWORD` | пароль пользователя БД `seafile` |
| `REDIS_PASSWORD` | пароль Redis |
| `JWT_PRIVATE_KEY` | ключ подписи JWT (обязателен в Seafile 12) |
| `SEAFILE_SERVER_HOSTNAME` | домен (production); используется и nginx-шаблоном |
| `LOCAL_IP` | IP сервера (lan-ssl, lan-http) |
| `SEAFILE_SERVER_PROTOCOL` | `https` |
| `TIME_ZONE` | по умолчанию `UTC` |
| `INIT_SEAFILE_ADMIN_EMAIL`, `INIT_SEAFILE_ADMIN_PASSWORD` | учётка администратора, применяется только при первом старте |
| `HTTP_PORT`, `HTTPS_PORT`, `LETSENCRYPT_EMAIL` | production |

`lan-http` использует свой набор имён (см. `lan-http/.env.example`):
`DB_ROOT_PASSWD`, `SEAFILE_ADMIN_EMAIL`, `SEAFILE_ADMIN_PASSWORD`, `LOCAL_IP`.

## Как удалить

```bash
cd production          # или lan-ssl
docker compose down -v

cd lan-http
docker-compose down -v
```

Затем удалить данные и секреты (необратимо — это база и файлы пользователей):

```bash
rm -rf /opt/seafile-data            # каталог данных, указанный при установке
rm -f .env
rm -rf certbot nginx/templates      # production
rm -rf nginx/certs                  # lan-ssl
rm -rf seafile-data seafile-mysql docker-compose.yml   # lan-http
```

## Ограничения и безопасность

- `.env` содержит root-пароль БД, пароль Redis и JWT-ключ. Скрипты создают его с правами `600`,
  и он в `.gitignore` — не коммитьте его и не раздавайте доступ к каталогу установки.
- Админский пароль печатается один раз в конце установки. Сохраните его и очистите
  скроллбэк терминала.
- `lan-http` работает без шифрования: пароли и файлы идут по сети открытым текстом.
  Только для доверенной локальной сети, наружу не публиковать.
- `lan-ssl` использует self-signed сертификат: браузеры и официальные клиенты Seafile
  будут требовать подтверждения исключения.
- MariaDB, Redis и Elasticsearch портов на хост не публикуют — доступ только изнутри
  docker-сети. Не добавляйте им `ports:`, если сервер смотрит в интернет.
- Бэкапов нет. Каталог данных и дамп MariaDB бэкапьте самостоятельно.
- Обновление Seafile между мажорными версиями требует чтения официальных release notes —
  сменить тег образа недостаточно.

## Донат

Если проект помог:

**USDT (TRC20):** `TDb2rmYkYGoX2o322JmPR12oAUJbkgtaWg`

![Donate QR](assets/donate_qr.png)
