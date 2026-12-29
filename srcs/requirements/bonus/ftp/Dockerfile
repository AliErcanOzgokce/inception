FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends vsftpd \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/run/vsftpd/empty

COPY conf/vsftpd.conf.template /etc/vsftpd.conf.template
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

# 21: control connection, 21100-21110: passive mode data connections.
EXPOSE 21 21100-21110

ENTRYPOINT ["init.sh"]
# background=NO (in the config): vsftpd stays in the foreground as PID 1.
CMD ["vsftpd", "/etc/vsftpd.conf"]
