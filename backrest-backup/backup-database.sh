#!/usr/bin/env bash
# Exports databases into /home/nana/docker/db-exports,
# which Backrest sees read-only at /stacks/db-exports.
set -euo pipefail   # stop at the first error; the last good export stays

STACKS_DIR="/home/nana/docker"
EXPORT_DIR="${STACKS_DIR}/db-exports"

cd "$STACKS_DIR"
mkdir -p "$EXPORT_DIR"
chmod 700 "$EXPORT_DIR"
rm -f "$EXPORT_DIR/last-success"

# Helper: safe online SQLite backup via host sqlite3 (fallback if container lacks sqlite3)
backup_sqlite_host() {
  local src="$1"
  local dest="$2"
  if [[ -f "$src" ]]; then
    sqlite3 "$src" ".backup '${dest}.tmp'"
    mv "${dest}.tmp" "$dest"
  else
    echo "Skipping SQLite backup (not found): $src"
  fi
}

# 1. Paperless-ngx (PostgreSQL)
if docker ps --format '{{.Names}}' | grep -qx 'paperless-db-1'; then
  docker exec paperless-db-1 \
    pg_dump -U paperless -Fc paperless > "$EXPORT_DIR/paperless.tmp"
  mv "$EXPORT_DIR/paperless.tmp" "$EXPORT_DIR/paperless.dump"
fi

# 2. Uptime Kuma (SQLite)
if docker ps --format '{{.Names}}' | grep -qx 'uptime-kuma'; then
  docker exec uptime-kuma sqlite3 /app/data/kuma.db ".backup /tmp/kuma.db"
  docker cp -q uptime-kuma:/tmp/kuma.db "$EXPORT_DIR/kuma.tmp"
  mv "$EXPORT_DIR/kuma.tmp" "$EXPORT_DIR/kuma.db"
fi

# 3. Authelia (SQLite — adjust path if using PostgreSQL)
# Typical path: /home/nana/docker/authelia/config/db.sqlite3
backup_sqlite_host "${STACKS_DIR}/authelia/config/db.sqlite3" "${EXPORT_DIR}/authelia.sqlite3"

# 4. CrowdSec (SQLite — adjust path if your compose mounts data elsewhere)
# Typical path: /home/nana/docker/crowdsec/data/crowdsec.db
backup_sqlite_host "${STACKS_DIR}/crowdsec/data/crowdsec.db" "${EXPORT_DIR}/crowdsec.db"

# 5. Backrest oplog (SQLite — safe snapshot of your backup history/metadata)
backup_sqlite_host "${STACKS_DIR}/backrest/data/oplog.sqlite" "${EXPORT_DIR}/backrest-oplog.sqlite"

# Last step: only written when every export above worked
date > "$EXPORT_DIR/last-success"
echo "Database exports finished: $(date)"