# ---------------------------------------------------------------------------
# Inception
# ---------------------------------------------------------------------------
# srcs/.env is KEY=VALUE without quotes, so make can read it directly.
# It gives us LOGIN and DATA_PATH (see srcs/.env.example).
-include srcs/.env

LOGIN     ?= $(shell whoami)
DATA_PATH ?= /home/$(LOGIN)/data
COMPOSE    = docker compose -f srcs/docker-compose.yml
# No provenance attestation in the images. With Docker's containerd image
# store the attestation changes on every build, so a second `make` gave the
# same image a new ID and `docker compose ps` showed sha256:... instead of
# nginx:inception for the running containers.
export BUILDX_NO_DEFAULT_ATTESTATIONS := 1
# The same, with the bonus services: used by every command that must also
# see the bonus containers (stop, down, clean...).
COMPOSE_ALL = $(COMPOSE) --profile bonus
SECRETS    = db_password db_root_password credentials ftp_password

# Mandatory part: nginx, wordpress, mariadb.
all: check
	mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress
	BONUS=0 $(COMPOSE) up -d --build

# Mandatory part + bonus services (redis, ftp, adminer, website, backup).
bonus: check
	mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress $(DATA_PATH)/backup
	BONUS=1 $(COMPOSE_ALL) up -d --build

# Create srcs/.env and secrets/*.txt with random passwords (missing files only).
setup:
	@mkdir -p secrets
	@test -f srcs/.env || sed "s/__LOGIN__/$(LOGIN)/g" srcs/.env.example > srcs/.env
	@for f in db_password db_root_password ftp_password; do \
		test -f secrets/$$f.txt || openssl rand -base64 18 | tr -d '/+=' > secrets/$$f.txt; \
	done
	@test -f secrets/credentials.txt || { \
		echo "WP_ADMIN_PASSWORD=$$(openssl rand -base64 18 | tr -d '/+=')"; \
		echo "WP_USER_PASSWORD=$$(openssl rand -base64 18 | tr -d '/+=')"; \
	} > secrets/credentials.txt
	@echo "srcs/.env and secrets/ are ready (login: $(LOGIN))."
	@echo "Do not forget: echo '127.0.0.1 $(LOGIN).42.fr' | sudo tee -a /etc/hosts"

# Make sure the local, git-ignored files exist before starting.
check:
	@test -f srcs/.env || { echo "missing srcs/.env (run 'make setup')"; exit 1; }
	@for f in $(SECRETS); do \
		test -f secrets/$$f.txt || { echo "missing secrets/$$f.txt (run 'make setup')"; exit 1; }; \
	done

# Stop the containers without deleting them.
stop:
	$(COMPOSE_ALL) stop

# Start stopped containers again.
start:
	$(COMPOSE_ALL) start

# Remove containers and network; images, volumes and data stay.
down:
	$(COMPOSE_ALL) down

ps:
	$(COMPOSE_ALL) ps

logs:
	$(COMPOSE_ALL) logs -f

# Remove containers, images, volumes and network. Data on the host stays.
clean:
	$(COMPOSE_ALL) down --rmi all -v

# Also remove the data stored on the host.
fclean: clean
	sudo rm -rf $(DATA_PATH)

re: fclean all

.PHONY: all bonus setup check stop start down ps logs clean fclean re
