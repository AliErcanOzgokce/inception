FROM debian:bookworm

ARG ADMINER_VERSION=5.4.1

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        php8.2-fpm php8.2-mysql curl ca-certificates \
    && mkdir -p /run/php /var/www/adminer \
    && curl -fsSL -o /var/www/adminer/index.php \
        "https://github.com/vrana/adminer/releases/download/v${ADMINER_VERSION}/adminer-${ADMINER_VERSION}.php" \
    && chown -R www-data:www-data /var/www/adminer \
    && apt-get purge -y curl \
    && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

COPY conf/www.conf /etc/php/8.2/fpm/pool.d/www.conf

EXPOSE 9000

# -F: php-fpm stays in the foreground as PID 1.
CMD ["php-fpm8.2", "-F"]
