FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        php8.2-fpm php8.2-mysql php8.2-curl php8.2-gd php8.2-mbstring \
        php8.2-xml php8.2-zip php8.2-intl php8.2-redis \
        mariadb-client curl ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/php

# WP-CLI: command line tool used to download, configure and install WordPress.
RUN curl -fsSL -o /usr/local/bin/wp \
        https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp

COPY conf/www.conf /etc/php/8.2/fpm/pool.d/www.conf
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

WORKDIR /var/www/html

EXPOSE 9000

ENTRYPOINT ["init.sh"]
# -F: stay in the foreground (no daemon), so php-fpm can be PID 1.
CMD ["php-fpm8.2", "-F"]
