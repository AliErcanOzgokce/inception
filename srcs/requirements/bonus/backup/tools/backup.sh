#!/bin/bash
# Dump the WordPress database into /backup (the "backup" volume).
# Run by cron, or by hand: docker exec backup backup.sh
set -euo pipefail

if [ -f /etc/backup.env ]; then
    # shellcheck disable=SC1091
    . /etc/backup.env
fi
KEEP="${BACKUP_KEEP:-7}"

FILE="/backup/${MYSQL_DATABASE}_$(date +%Y%m%d_%H%M%S).sql.gz"

mariadb-dump -h mariadb -u "$MYSQL_USER" -p"$(cat /run/secrets/db_password)" \
    --single-transaction --no-tablespaces "$MYSQL_DATABASE" | gzip > "$FILE"
echo "[backup] $(date '+%F %T') wrote ${FILE} ($(du -h "$FILE" | cut -f1))"

# Keep only the newest $KEEP dumps.
ls -1t /backup/*.sql.gz | tail -n +"$((KEEP + 1))" | xargs -r rm -f
