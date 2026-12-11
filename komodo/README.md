Use this to generate a Komodo .env with fresh random secrets and a MongoDB password. Replace the domain and initial admin credentials before running it:

```bash
umask 077
cat <<EOF > .env
COMPOSE_KOMODO_IMAGE_TAG=2
COMPOSE_KOMODO_BACKUPS_PATH=./backups

KOMODO_DATABASE_USERNAME=admin
KOMODO_DATABASE_PASSWORD=$(openssl rand -hex 24)

KOMODO_HOST=https://komodo.linuxpad.blog
KOMODO_TITLE=Komodo
KOMODO_LOCAL_AUTH=true
KOMODO_INIT_ADMIN_USERNAME=admin
KOMODO_INIT_ADMIN_PASSWORD=$(openssl rand -hex 24)

KOMODO_JWT_SECRET=$(openssl rand -hex 32)
KOMODO_WEBHOOK_SECRET=$(openssl rand -hex 32)
KOMODO_FIRST_SERVER_NAME=Local

PERIPHERY_ROOT_DIRECTORY=/etc/komodo
EOF

docker compose config --quiet && echo "Compose configuration is valid."
```


The generated admin password is stored in .env; retrieve it with:

```bash
grep '^KOMODO_INIT_ADMIN_PASSWORD=' .env
```
