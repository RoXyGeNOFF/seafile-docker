# Seafile в Docker

[![CI](https://github.com/RoXyGeNOFF/seafile-docker/actions/workflows/ci.yml/badge.svg)](https://github.com/RoXyGeNOFF/seafile-docker/actions/workflows/ci.yml)

Своё облако для файлов одной командой. Работает с доменом и Let's Encrypt, в локальной сети по HTTPS или по HTTP. Бэкап и восстановление в комплекте.

*Self-hosted Seafile 13 CE in one command: public domain or LAN, with backup and restore tested on every commit. Docs in Russian.*

```bash
git clone https://github.com/RoXyGeNOFF/seafile-docker.git
cd seafile-docker
sudo ./install.sh
```

Скрипт спросит, как вы будете открывать Seafile, сам создаст пароли и дождётся запуска.

| Режим | Адрес | Что нужно |
|---|---|---|
| `domain` | `https://cloud.example.com` | домен направлен на сервер, открыты порты 80 и 443 |
| `lan-https` | `https://192.168.1.10` | подтвердить самоподписанный сертификат в браузере |
| `lan-http` | `http://192.168.1.10` | только доверенная сеть: пароли идут без шифрования |

Без вопросов, например для Ansible:

```bash
sudo MODE=lan-https HOST=192.168.1.10 PORT=8443 ADMIN_EMAIL=me@example.com ./install.sh
```

## Что внутри

Seafile CE 13, MariaDB 10.11, Redis 7 и Caddy. Caddy сам получает и продлевает сертификаты. Наружу открыт только он.

Нужны Linux, Docker с Compose v2, `openssl` и около 2 ГБ памяти.

## Бэкап и восстановление

```bash
sudo ./backup.sh                    # архив в /opt/seafile-data/backups
sudo ./backup.sh /mnt/nas           # в другое место
sudo ./restore.sh архив.tar.gz      # на этом или на новом сервере
```

В архив входят база, файлы и `.env` с паролями, поэтому храните его как секрет. Seafile во время бэкапа продолжает работать. `restore.sh` не удаляет текущие данные, а переименовывает их.

По расписанию, каждую ночь в 3:00, с хранением 14 дней:

```cron
0 3 * * * root KEEP_DAYS=14 /путь/к/seafile-docker/backup.sh /mnt/nas
```

Архив на том же диске не спасёт, если диск умрёт. Копируйте его на другую машину.

## Доступ к домашнему серверу из интернета

Если вы пробрасываете порт на роутере, адрес в браузере должен совпадать с адресом в настройках, иначе не заработают вход и загрузка файлов. Установите с внешним адресом в `HOST` и пробрасывайте порт без изменения номера: `8443` снаружи на `8443` внутри.

Мобильные клиенты могут не принять самоподписанный сертификат. Для телефона лучше взять домен и режим `domain`.

## Управление

```bash
docker compose ps                   # состояние
docker compose logs -f seafile      # логи
docker compose down                 # остановить, данные останутся
```

Настройки лежат в `.env`, после правки запустите `sudo ./install.sh`. Пароль администратора из `.env` действует только при первой установке, дальше он меняется в интерфейсе.

**Обновление:** сделайте бэкап, поменяйте версию образа в `compose.yml`, запустите `sudo ./install.sh`. Перед переходом на новую мажорную версию прочитайте [заметки Seafile](https://manual.seafile.com/latest/upgrade/upgrade_docker/): откатить базу назад нельзя.

## Как это проверяется

На каждый коммит CI [ставит Seafile с нуля](.github/workflows/ci.yml) в локальных режимах, входит через браузерную форму и API, загружает файл, делает бэкап, **удаляет все данные**, восстанавливает и сверяет файл побайтно. Режим `domain` в CI проверен только на корректность конфига: для сертификата нужен настоящий домен.

## Прежние версии

Здесь объединены три репозитория: `seafilefinal`, `SeaFile-ALLinOne` и `SeaFile-WithRedis-ALLinOne`. Прежний код этого репозитория сохранён в теге [`v1-final`](https://github.com/RoXyGeNOFF/seafile-docker/tree/v1-final). Автоматического перехода со старых установок нет. Если у вас работает старая, оставайтесь на ней или перенесите файлы через клиент Seafile.

## Лицензия

[MIT](LICENSE)

<sub>Поддержать проект: USDT TRC20 `TDb2rmYkYGoX2o322JmPR12oAUJbkgtaWg`</sub>
