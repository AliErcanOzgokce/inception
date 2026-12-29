FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends redis-server \
    && rm -rf /var/lib/apt/lists/*

COPY conf/inception.conf /etc/redis/inception.conf

EXPOSE 6379

# The package creates the unprivileged "redis" user.
USER redis

# daemonize no (in the config): redis-server stays in the foreground as PID 1.
CMD ["redis-server", "/etc/redis/inception.conf"]
