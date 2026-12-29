#!/bin/bash
set -e

: "${DOMAIN_NAME:?DOMAIN_NAME is not set}"

# Self-signed certificate, created once per container.
if [ ! -f /etc/nginx/ssl/inception.crt ]; then
    echo "[nginx] generating self-signed certificate for ${DOMAIN_NAME}"
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
        -keyout /etc/nginx/ssl/inception.key \
        -out    /etc/nginx/ssl/inception.crt \
        -subj   "/C=TR/L=Kocaeli/O=42/CN=${DOMAIN_NAME}" 2> /dev/null
fi

# Put the domain name into the server config.
sed "s/__DOMAIN_NAME__/${DOMAIN_NAME}/g" \
    /etc/nginx/templates/inception.conf.template \
    > /etc/nginx/conf.d/inception.conf

# nginx replaces the shell and becomes PID 1.
exec "$@"
