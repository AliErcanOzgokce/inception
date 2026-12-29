FROM debian:bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 \
    && rm -rf /var/lib/apt/lists/*

# HTML/CSS/JavaScript only, no PHP. Served under /site/ (nginx proxies it).
COPY site/ /srv/www/site/

EXPOSE 8080

# www-data exists in the Debian base image: no need to run as root.
USER www-data

# Python's built-in static file server, in the foreground as PID 1.
CMD ["python3", "-m", "http.server", "8080", "--bind", "0.0.0.0", "--directory", "/srv/www"]
