*This project has been created as part of the 42 curriculum by <login>.*

# Inception

## Description

Inception is a small web infrastructure built with Docker Compose inside a
virtual machine. Three services run in three separate containers, each built
from my own Dockerfile on top of `debian:bookworm` (the penultimate stable
Debian release):

| Service     | Role                                                   | Port (inside the network) |
|-------------|--------------------------------------------------------|---------------------------|
| `nginx`     | Only entry point. TLSv1.2 / TLSv1.3, serves static files, forwards PHP to php-fpm | 443 (published) |
| `wordpress` | WordPress + php-fpm, installed and configured with WP-CLI | 9000 |
| `mariadb`   | WordPress database                                     | 3306 |

```
browser --443/TLS--> nginx --FastCGI:9000--> wordpress --SQL:3306--> mariadb
                       \______ volume: wordpress ______/              volume: mariadb
```

### Project description and design choices

* **One process per container, PID 1 is the real server.** Each image has an
  `init.sh` entrypoint that does the one-time setup and then runs
  `exec "$@"`, so `nginx -g "daemon off;"`, `php-fpm8.2 -F` or `mariadbd`
  replaces the shell and receives the signals. No `tail -f`, `sleep infinity`
  or infinite loops.
* **Start order with health checks.** `wordpress` waits until `mariadb` is
  healthy, `nginx` waits until `wordpress` (port 9000) is healthy.
* **Images are built locally** (`image: <service>:inception`), never pulled,
  and never tagged `latest`.
* **Idempotent setup.** MariaDB creates the database only if its directory is
  missing; WordPress installs only if `wp-config.php` is missing. Restarting
  or rebooting keeps all data.

#### Virtual Machines vs Docker
A VM emulates hardware and boots its own kernel and full OS, which costs
gigabytes and minutes. A container is an isolated process that shares the
host kernel (namespaces limit what it sees, cgroups limit what it uses), so it
starts in seconds and weighs megabytes. Isolation is weaker than a VM's. Here
the VM is the host and Docker isolates the services inside it.

#### Secrets vs Environment Variables
Environment variables (`srcs/.env`) hold non-sensitive configuration: domain,
user names, database name. They are visible to every process in the container
and in `docker inspect`. All passwords are **Docker secrets**
(`secrets/*.txt`), mounted read-only as files under `/run/secrets/` only in
the containers that need them, and never baked into an image. Both `.env` and
`secrets/*.txt` are git-ignored.

#### Docker Network vs Host Network
With `network: host` a container uses the host's network stack directly:
no isolation, and ports 3306/9000 would be reachable from outside. The
project uses a user-defined bridge network `inception`: containers find each
other by service name through Docker's internal DNS, and only nginx's 443 is
published to the host.

#### Docker Volumes vs Bind Mounts
A bind mount maps an arbitrary host path straight into a container and is
managed by you. A named volume is declared under `volumes:`, managed by Docker
(`docker volume ls/inspect`) and referenced by name. The subject requires named
volumes whose data lives in `/home/<login>/data`, so both volumes use the
`local` driver with `driver_opts` (`type: none`, `o: bind`, `device: ...`)
to choose where Docker stores them. They remain named volumes.

## Instructions

Requirements: a Linux VM with `docker`, the `docker compose` plugin, `make`
and `openssl`.

```sh
make setup                       # creates srcs/.env and secrets/*.txt (random passwords)
# edit srcs/.env if your login differs from `whoami`
echo "127.0.0.1 <login>.42.fr" | sudo tee -a /etc/hosts
make                             # builds the images and starts the stack
```

Open `https://<login>.42.fr` and accept the self-signed certificate warning.

| Target        | Effect |
|---------------|--------|
| `make`        | create data dirs, build and start |
| `make stop` / `make start` | stop / start the containers |
| `make down`   | remove containers and network (data kept) |
| `make clean`  | also remove images and volumes (data on host kept) |
| `make fclean` | also delete `/home/<login>/data` |
| `make re`     | `fclean` then `all` |
| `make ps` / `make logs` | status / follow logs |

See [USER_DOC.md](USER_DOC.md) and [DEV_DOC.md](DEV_DOC.md) for details.

## Resources

**Docker & Compose**
* [Dockerfile reference](https://docs.docker.com/reference/dockerfile/)
* [Compose file reference](https://docs.docker.com/reference/compose-file/)
* [Environment variables in Compose](https://docs.docker.com/compose/how-tos/environment-variables/)
* [Manage secrets in Compose](https://docs.docker.com/compose/how-tos/use-secrets/)
* [Volumes with Compose](https://docs.docker.com/engine/storage/volumes/#use-a-volume-with-docker-compose) /
  [Bind mounts with Compose](https://docs.docker.com/engine/storage/bind-mounts/#use-a-bind-mount-with-docker-compose)
* [Bridge network driver](https://docs.docker.com/engine/network/drivers/bridge/)
* [Start containers automatically (restart policies)](https://docs.docker.com/engine/containers/start-containers-automatically/)
* [Dockerfile best practices](https://docs.docker.com/build/building/best-practices/)

**WordPress & PHP**
* [WP-CLI commands](https://developer.wordpress.org/cli/commands/)
* [Configuring wp-config.php](https://developer.wordpress.org/advanced-administration/wordpress/wp-config/)
* [PHP-FPM configuration](https://www.php.net/manual/en/install.fpm.configuration.php)

**MariaDB**
* [MariaDB documentation](https://mariadb.com/kb/en/) (`mariadb-install-db`, server options)

**NGINX & TLS**
* [NGINX beginner's guide](https://nginx.org/en/docs/beginners_guide.html)
* [`daemon` directive](https://nginx.org/en/docs/ngx_core_module.html#daemon)
* [`ngx_http_ssl_module`](https://nginx.org/en/docs/http/ngx_http_ssl_module.html)
* [`ngx_http_fastcgi_module`](https://nginx.org/en/docs/http/ngx_http_fastcgi_module.html)
* [`resolver` directive](https://nginx.org/en/docs/http/ngx_http_core_module.html#resolver)
* [OpenSSL `req` manual](https://docs.openssl.org/3.0/man1/openssl-req/)
* [TLS configuration generator](https://configurator.tlsref.org/)

**Other**
* Enes Hazır, "42Kocaeli Inception Projesi | Docker-Wordpress-MariaDB" (Medium, 2023)
* Turkish study notes on the subject, Docker commands and keywords

### Use of AI
An AI assistant (Claude) was used to draft the first version of the
Dockerfiles, entrypoint scripts, Compose file, Makefile and these documents,
following the subject and my study notes, and to check them against the
subject rules (no passwords in images, no `latest`, no forbidden
entrypoints). I reviewed, tested and can explain every line.
