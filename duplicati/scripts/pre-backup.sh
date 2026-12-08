#!/usr/bin/env bash
set -Eeuo pipefail

DUMP_DIR="/dumps"
mkdir -p "$DUMP_DIR"
chmod 700 "$DUMP_DIR"

# Set these to your actual Compose container/service names.
: "${POSTGRES_CONTAINER:?POSTGRES_CONTAINER is not set}"
: "${POSTGRES_USER:?POSTGRES_USER is not set}"
: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is not set}"
: "${MARIADB_CONTAINER:?MARIADB_CONTAINER is not set}"
: "${MARIADB_USER:?MARIADB_USER is not set}"
: "${MARIADB_PASSWORD:?MARIADB_PASSWORD is not set}"

command -v docker >/dev/null || {
    echo "docker CLI is missing from the Duplicati container." >&2
    exit 1
}

# Avoid leaving old dumps that might be mistaken for fresh ones.
rm -f "$DUMP_DIR/postgres_all.sql" "$DUMP_DIR/mariadb_all.sql"

# PostgreSQL: dump all databases, roles, and other cluster-wide objects.
docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" "$POSTGRES_CONTAINER" \
    pg_dumpall --username="$POSTGRES_USER" \
    > "$DUMP_DIR/postgres_all.sql"

# MariaDB: dump all databases. The client must be available in that container.
docker exec "$MARIADB_CONTAINER" sh -c \
    'exec mariadb-dump --all-databases --single-transaction --user="$1" --password="$2"' \
    sh "$MARIADB_USER" "$MARIADB_PASSWORD" \
    > "$DUMP_DIR/mariadb_all.sql"

chmod 600 "$DUMP_DIR/postgres_all.sql" "$DUMP_DIR/mariadb_all.sql"
echo "Database dumps created in $DUMP_DIR"
