#!/usr/bin/env bash
set -Eeuo pipefail

DUMP_DIR="/dumps"
mkdir -p "$DUMP_DIR"
chmod 700 "$DUMP_DIR"

command -v docker >/dev/null 2>&1 || {
    echo "Docker CLI is missing from the Duplicati container." >&2
    exit 1
}

created=0

# Configure these variables in Compose/.env only when you have PostgreSQL.
if [[ -n "${POSTGRES_CONTAINER:-}" ]]; then
    : "${POSTGRES_USER:?Set POSTGRES_USER when POSTGRES_CONTAINER is set}"
    : "${POSTGRES_PASSWORD:?Set POSTGRES_PASSWORD when POSTGRES_CONTAINER is set}"

    rm -f "$DUMP_DIR/postgres_all.sql"
    docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" "$POSTGRES_CONTAINER" \
        pg_dumpall --username="$POSTGRES_USER" \
        > "$DUMP_DIR/postgres_all.sql"
    chmod 600 "$DUMP_DIR/postgres_all.sql"
    echo "Created PostgreSQL dump."
    created=1
fi

# Configure these variables in Compose/.env only when you have MariaDB.
if [[ -n "${MARIADB_CONTAINER:-}" ]]; then
    : "${MARIADB_USER:?Set MARIADB_USER when MARIADB_CONTAINER is set}"
    : "${MARIADB_PASSWORD:?Set MARIADB_PASSWORD when MARIADB_CONTAINER is set}"

    rm -f "$DUMP_DIR/mariadb_all.sql"
    docker exec "$MARIADB_CONTAINER" sh -c \
        'export MYSQL_PWD="$1"; exec mariadb-dump --all-databases --single-transaction --user="$2"' \
        sh "$MARIADB_PASSWORD" "$MARIADB_USER" \
        > "$DUMP_DIR/mariadb_all.sql"
    chmod 600 "$DUMP_DIR/mariadb_all.sql"
    echo "Created MariaDB dump."
    created=1
fi

if [[ "$created" -eq 0 ]]; then
    echo "No database containers configured; no database dumps created."
fi
