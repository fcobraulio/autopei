#!/usr/bin/env bash
# Cópia de segurança do banco do AutoPEI (inclui os anexos/laudos, que ficam no banco).
# Uso:   ./deploy/backup.sh            → deploy/backups/autopei_AAAA-MM-DD_HHMM.sql.gz
# Agende no cron da VM (todo dia às 2h):
#   0 2 * * * cd /opt/autopei && ./deploy/backup.sh >> deploy/backups/backup.log 2>&1
# Mantém os últimos 30 arquivos. Copie a pasta deploy/backups para FORA da VM periodicamente.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p deploy/backups
arquivo="deploy/backups/autopei_$(date +%F_%H%M).sql.gz"
docker compose exec -T db pg_dump -U autopei --clean --if-exists autopei | gzip > "$arquivo"
echo "$(date '+%F %T') backup: $arquivo ($(du -h "$arquivo" | cut -f1))"
ls -1t deploy/backups/autopei_*.sql.gz | tail -n +31 | xargs -r rm --
