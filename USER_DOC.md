# User documentation

## What the stack provides

* A WordPress website at `https://<login>.42.fr` (HTTPS only, port 443).
* The WordPress admin panel at `https://<login>.42.fr/wp-admin`.
* Behind it: NGINX (web server, TLS), WordPress with php-fpm, MariaDB (database).
  Only NGINX is reachable from outside.

## Start and stop

Run these from the repository root:

```sh
make          # build if needed and start everything
make stop     # stop the containers (nothing is deleted)
make start    # start them again
make down     # remove the containers (website data is kept)
```

The first `make` takes a few minutes (packages and WordPress are downloaded).

## Access the website and the admin panel

1. Make sure `/etc/hosts` contains `127.0.0.1 <login>.42.fr`.
2. Open `https://<login>.42.fr`. The certificate is self-signed, so the browser
   shows a warning: choose *Advanced -> Accept the risk and continue*.
3. Log in at `https://<login>.42.fr/wp-login.php`.

## Credentials

| What | User name (in `srcs/.env`) | Password (in `secrets/`) |
|------|----------------------------|--------------------------|
| WordPress administrator | `WP_ADMIN_USER` | `credentials.txt` -> `WP_ADMIN_PASSWORD` |
| WordPress author        | `WP_USER`       | `credentials.txt` -> `WP_USER_PASSWORD`  |
| Database user           | `MYSQL_USER`    | `db_password.txt` |
| Database root           | `root`          | `db_root_password.txt` |

These files are local only (git-ignored). `make setup` creates them with random
passwords. Passwords are applied at the **first** installation: to change a
WordPress password later, use *Users -> Profile* in the admin panel (or
`make fclean && make` to reinstall from scratch, which deletes all content).

## Check that the services work

```sh
make ps                                   # all three: Up (healthy)
curl -kI https://<login>.42.fr            # HTTP/1.1 200 OK
curl -m 5 -I http://<login>.42.fr         # fails: port 80 is closed
docker logs nginx | wordpress | mariadb   # look for errors
docker exec -it mariadb mariadb -u root -p   # then: SHOW DATABASES;
```
