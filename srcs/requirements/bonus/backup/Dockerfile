FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends cron mariadb-client \
    && rm -rf /var/lib/apt/lists/*

COPY tools/init.sh /usr/local/bin/init.sh
COPY tools/backup.sh /usr/local/bin/backup.sh
RUN chmod +x /usr/local/bin/init.sh /usr/local/bin/backup.sh

ENTRYPOINT ["init.sh"]
# -f: cron stays in the foreground as PID 1 and starts backup.sh on schedule.
CMD ["cron", "-f"]
