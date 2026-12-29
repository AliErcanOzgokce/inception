#!/bin/bash
set -e

: "${MYSQL_DATABASE:?MYSQL_DATABASE is not set}"
: "${MYSQL_USER:?MYSQL_USER is not set}"
SCHEDULE="${BACKUP_SCHEDULE:-0 3 * * *}"
KEEP="${BACKUP_KEEP:-7}"

# cron starts its jobs with an empty environment, so save the (non secret)
# values backup.sh needs. The password stays in /run/secrets/db_password.
cat > /etc/backup.env <<EOF
MYSQL_DATABASE=${MYSQL_DATABASE}
MYSQL_USER=${MYSQL_USER}
BACKUP_KEEP=${KEEP}
EOF

# Job output goes to PID 1's stdout, i.e. to `docker logs backup`.
echo "${SCHEDULE} root /usr/local/bin/backup.sh > /proc/1/fd/1 2>&1" \
    > /etc/cron.d/inception-backup
chmod 644 /etc/cron.d/inception-backup
echo "[backup] schedule: '${SCHEDULE}', keeping the last ${KEEP} dumps"

# cron replaces the shell and becomes PID 1.
exec "$@"
