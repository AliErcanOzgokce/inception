#!/bin/bash
set -e

# --- read secrets -----------------------------------------------------------
DB_PASSWORD="$(cat /run/secrets/db_password)"
# credentials.txt contains KEY=VALUE lines (WP_ADMIN_PASSWORD, WP_USER_PASSWORD)
while IFS='=' read -r key value; do
    case "$key" in
        WP_ADMIN_PASSWORD) WP_ADMIN_PASSWORD="$value" ;;
        WP_USER_PASSWORD)  WP_USER_PASSWORD="$value" ;;
    esac
done < /run/secrets/credentials

: "${DOMAIN_NAME:?}" "${MYSQL_DATABASE:?}" "${MYSQL_USER:?}"
: "${WP_TITLE:?}" "${WP_ADMIN_USER:?}" "${WP_ADMIN_EMAIL:?}"
: "${WP_USER:?}" "${WP_USER_EMAIL:?}"
: "${WP_ADMIN_PASSWORD:?missing in credentials}" "${WP_USER_PASSWORD:?missing in credentials}"

# The subject forbids 'admin' / 'administrator' in the admin username.
if echo "$WP_ADMIN_USER" | grep -qi 'admin'; then
    echo "[wordpress] WP_ADMIN_USER must not contain 'admin'" >&2
    exit 1
fi

# --- wait for mariadb (bounded, not an infinite loop) ------------------------
for i in $(seq 1 30); do
    if mariadb -h mariadb -u "$MYSQL_USER" -p"$DB_PASSWORD" \
            -e "SELECT 1" "$MYSQL_DATABASE" > /dev/null 2>&1; then
        break
    fi
    echo "[wordpress] waiting for mariadb ($i/30)"
    sleep 2
done

# --- install WordPress only on the first start --------------------------------
if [ ! -f wp-config.php ]; then
    echo "[wordpress] downloading and installing WordPress"
    wp core download --allow-root

    wp config create --allow-root \
        --dbname="$MYSQL_DATABASE" \
        --dbuser="$MYSQL_USER" \
        --dbpass="$DB_PASSWORD" \
        --dbhost=mariadb:3306

    wp core install --allow-root \
        --url="https://${DOMAIN_NAME}" \
        --title="$WP_TITLE" \
        --admin_user="$WP_ADMIN_USER" \
        --admin_password="$WP_ADMIN_PASSWORD" \
        --admin_email="$WP_ADMIN_EMAIL" \
        --skip-email

    wp user create --allow-root \
        "$WP_USER" "$WP_USER_EMAIL" \
        --role=author \
        --user_pass="$WP_USER_PASSWORD"
fi

# --- bonus: redis object cache, only with `make bonus` (BONUS=1) --------------
if [ "${BONUS:-0}" = "1" ]; then
    # After a reboot redis may start a little later: wait (bounded).
    for i in $(seq 1 30); do
        getent hosts redis > /dev/null 2>&1 && break
        echo "[wordpress] waiting for redis ($i/30)"
        sleep 1
    done
    echo "[wordpress] bonus: enabling the redis object cache"
    wp config set WP_REDIS_HOST redis --allow-root
    wp config set WP_REDIS_PORT 6379 --raw --allow-root
    wp config set WP_CACHE_KEY_SALT "$DOMAIN_NAME" --allow-root
    if ! wp plugin is-installed redis-cache --allow-root; then
        wp plugin install redis-cache --allow-root
    fi
    wp plugin activate redis-cache --allow-root
    wp redis enable --force --allow-root
elif [ -f wp-content/object-cache.php ]; then
    # started without the bonus: remove the cache drop-in, WordPress works as before
    echo "[wordpress] no bonus: disabling the redis object cache"
    rm -f wp-content/object-cache.php
fi

chown -R www-data:www-data /var/www/html

# php-fpm replaces the shell and becomes PID 1.
exec "$@"
