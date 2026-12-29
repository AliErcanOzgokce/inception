FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends nginx openssl \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/nginx/sites-enabled/default \
    && rm -rf /var/www/html/* \
    && mkdir -p /etc/nginx/ssl

COPY conf/inception.conf.template /etc/nginx/templates/inception.conf.template
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

EXPOSE 443

ENTRYPOINT ["init.sh"]
# "daemon off" keeps nginx in the foreground so it can be PID 1.
CMD ["nginx", "-g", "daemon off;"]
