#!/usr/bin/env bash
# Отдаёт свежую копию базы в стандартный вывод — для резервного копирования на ПК (deploy/windows/backup-pull.ps1).
# Запускается НЕ руками, а SSH-ключом с ПК: в /root/.ssh/authorized_keys у этого ключа зашита только эта команда
# (restrict,command="bash /home/deploy/vegas/backup-send.sh") — ключ не даёт ни консоли, ни других команд.
#
# Копия за сегодня уже есть (ночной cron из docs/deploy.md) — отдаём её. Нет — делаем сейчас тем же способом.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p backups
today="backups/$(date +%F).sql.gz"
if [ ! -s "$today" ]; then
  DB_USER=$(grep '^DB_USER=' .env | cut -d= -f2)
  # сначала во временный файл: оборвётся на середине — недоделанная копия не выдаст себя за целую
  docker compose exec -T postgres pg_dumpall -U "$DB_USER" | gzip > "$today.part"
  mv "$today.part" "$today"
fi
cat "$today"
