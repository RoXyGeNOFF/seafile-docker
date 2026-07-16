
# 🚀 Seafile ALL-in-One (Local Network Edition)

Готовый docker-compose для запуска **Seafile Community Edition** в локальной сети.
Готов к автосинхронизации на ноутбуке и телефоне через официальные клиенты Seafile. https://www.seafile.com/en/download/

## 🚀 Быстрый старт

```bash
git clone https://github.com/RoXyGeNOFF/seafilefinal.git
cd seafilefinal
cd lan-http
cp .env.example .env
nano .env   # впишите свои значения (IP, Email, пароли)
chmod +x install.sh
./install.sh
```

После запуска откройте в браузере: `http://<ВАШ_IP>`

## ✨ Стек

- Seafile CE 12 (`seafileltd/seafile-mc:12.0.14`)
- MariaDB 10.11
- Memcached 1.6

## ⚠️ Внимание

Вариант работает по HTTP без шифрования — пароли и файлы идут по сети открытым текстом.
Только для доверенной локальной сети. Пароли из `.env.example` нужно заменить: с ними
скрипт не запустится.
