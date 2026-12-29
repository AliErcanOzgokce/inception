# Developer documentation

## Prerequisites

* A Linux virtual machine (e.g. Debian) with: `docker`, the `docker compose`
  plugin (v2.20 or newer, for `depends_on.required`), `make`, `openssl`, and
  `sudo` rights.
* Your user in the `docker` group: `sudo usermod -aG docker $USER` (log in again).

## Set up from scratch

```sh
git clone <repo> inception && cd inception
make setup
```

`make setup` creates the git-ignored files that the repository does not contain:

| File | Content |
|------|---------|
| `srcs/.env` | from `srcs/.env.example`, with `__LOGIN__` replaced by `whoami` (or `make setup LOGIN=xxx`). Domain, data path, user names, DB name. No passwords. |
| `secrets/db_password.txt` | password of the WordPress DB user |
| `secrets/db_root_password.txt` | MariaDB root password |
| `secrets/credentials.txt` | `WP_ADMIN_PASSWORD=...` and `WP_USER_PASSWORD=...` |
| `secrets/ftp_password.txt` | password of the FTP user (bonus) |

Then add the domain to `/etc/hosts`:

```sh
echo "127.0.0.1 <login>.42.fr" | sudo tee -a /etc/hosts
```

Rule: `WP_ADMIN_USER` must not contain `admin` (the WordPress entrypoint refuses it).

## Build and launch

```sh
make            # = check + mkdir data dirs + docker compose up -d --build
```

The Makefile calls `docker compose -f srcs/docker-compose.yml`, which builds
each image from `srcs/requirements/<service>/Dockerfile` and tags it
`<service>:inception`.

`make bonus` runs `BONUS=1 docker compose --profile bonus up -d --build`: the
bonus services are in the same Compose file under the profile `bonus`, and
`BONUS=1` tells the wordpress entrypoint to enable the redis cache. Switching
between `make` and `make bonus` recreates the wordpress container (its
`BONUS` variable changes); the data is kept. `stop`, `down`, `clean` etc. always
include the bonus profile.

## Layout

```
Makefile
secrets/                     (git-ignored *.txt)
srcs/
  docker-compose.yml
  .env.example  (.env git-ignored)
  requirements/
    mariadb/   Dockerfile  conf/50-server.cnf          tools/init.sh
    wordpress/ Dockerfile  conf/www.conf               tools/init.sh
    nginx/     Dockerfile  conf/inception.conf.template tools/init.sh
    bonus/
      redis/   Dockerfile  conf/inception.conf
      ftp/     Dockerfile  conf/vsftpd.conf.template   tools/init.sh
      adminer/ Dockerfile  conf/www.conf
      website/ Dockerfile  site/ (index.html, style.css, app.js)
      backup/  Dockerfile  tools/init.sh tools/backup.sh
```

Every `init.sh` performs the first-run setup and ends with `exec "$@"`, so the
Dockerfile's `CMD` (the server, in the foreground) becomes PID 1.

## Useful commands

```sh
make ps | make logs | make stop | make start | make down
make clean      # containers + images + volumes (host data kept)
make fclean     # clean + sudo rm -rf /home/<login>/data
make re         # fclean + all

docker exec -it wordpress bash
docker exec wordpress wp user list --allow-root
docker exec -it mariadb mariadb -u root -p
docker volume inspect wordpress mariadb
docker network inspect inception
docker inspect -f '{{.RestartCount}}' mariadb
```

After changing a port or config file, run `make down && make`.

Where each port lives:

| Port | Files to change |
|------|-----------------|
| 443 published (host side) | `docker-compose.yml` `ports: "XXXX:443"`, then `wp option update home/siteurl https://<login>.42.fr:XXXX` |
| 443 inside nginx | `inception.conf.template` `listen`, and the right side of `ports:` |
| 9000 php-fpm | `www.conf` `listen`, `inception.conf.template` `set $php_upstream wordpress:XXXX;`, compose wordpress healthcheck |
| 3306 mariadb | `50-server.cnf` `port`, wordpress `init.sh` (`-P`, `--dbhost`), then `wp config set DB_HOST mariadb:XXXX` |

NGINX resolves `wordpress` through Docker's DNS (`resolver 127.0.0.11`) at
request time, so a recreated wordpress container with a new IP does not cause
502 errors.

## Where the data lives

| Volume | Mounted at | Host directory |
|--------|-----------|----------------|
| `mariadb`   | `/var/lib/mysql` in `mariadb` | `/home/<login>/data/mariadb` |
| `wordpress` | `/var/www/html` in `wordpress` and `nginx` | `/home/<login>/data/wordpress` |

| `backup` (bonus) | `/backup` in `backup` | `/home/<login>/data/backup` |

Restore a dump (bonus):

```sh
gunzip -c /home/<login>/data/backup/wordpress_<date>.sql.gz \
  | docker exec -i mariadb sh -c 'mariadb -u root -p"$(cat /run/secrets/db_root_password)" wordpress'
```

Bonus commands:

```sh
docker exec wordpress wp redis status --allow-root   # Status: Connected
docker exec redis redis-cli info stats | grep keyspace
docker exec ftp cat /var/log/vsftpd.log
docker exec backup backup.sh && ls /home/<login>/data/backup
```

They are named volumes (`local` driver, `driver_opts` set the host directory),
so the data survives `make down`, `make clean`, container crashes and VM
reboots. Only `make fclean` deletes it. The TLS certificate is generated inside
the nginx container and is recreated when the container is recreated.
