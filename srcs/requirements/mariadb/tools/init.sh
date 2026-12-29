#!/bin/bash
set -e

# Passwords come from docker secrets (mounted under /run/secrets),
# never from the image or from the .env file.
DB_PASSWORD="$(cat /run/secrets/db_password)"
DB_ROOT_PASSWORD="$(cat /run/secrets/db_root_password)"

: "${MYSQL_DATABASE:?MYSQL_DATABASE is not set}"
: "${MYSQL_USER:?MYSQL_USER is not set}"

# The volume directory is created on the host, so fix its owner.
chown -R mysql:mysql /var/lib/mysql

# First start: the data directory is empty -> create system tables.
if [ ! -d /var/lib/mysql/mysql ]; then
    echo "[mariadb] initializing data directory"
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql > /dev/null
fi

# Create the database and the users only once.
if [ ! -d "/var/lib/mysql/${MYSQL_DATABASE}" ]; then
    echo "[mariadb] creating database '${MYSQL_DATABASE}' and user '${MYSQL_USER}'"
    # --bootstrap runs the SQL from stdin without networking, then exits.
    mariadbd --user=mysql --bootstrap <<EOF
FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';
DELETE FROM mysql.user WHERE User='';
FLUSH PRIVILEGES;
EOF
fi

# Replace this shell with the server: mariadbd becomes PID 1 and
# receives the signals (docker stop -> SIGTERM -> clean shutdown).
exec "$@"
