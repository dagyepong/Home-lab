#!/usr/bin/env bash
# Loads exports from /home/nana/docker/db-exports and starts the apps.
# Designed for a fresh server/restore: targets that already have data are skipped.
set -euo pipefail   # stop at the first error
stop() { echo "Stopped: $1"; exit 1; }

STACKS_DIR="/home/nana/docker"
EXPORT_DIR="${STACKS_DIR}/db-exports"

cd "$STACKS_DIR"
[ -d "$EXPORT_DIR" ] || stop "Missing export directory: $EXPORT_DIR"

# 1. Paperless-ngx (PostgreSQL): restore only if export exists and DB is empty
if [ -s "${EXPORT_DIR}/paperless.dump" ] && [ -d "${STACKS_DIR}/paperless-ngx" ]; then
  cd "${STACKS_DIR}/paperless-ngx"
  docker compose up -d db
  SECONDS=0
  until docker exec paperless-db-1 pg_isready -q -h 127.0.0.1; do
    [ "$SECONDS" -lt 120 ] || stop "the Paperless database doesn't start."
    sleep 1
  done
  tables=$(docker exec paperless-db-1 psql -U paperless -d paperless \
    -Atc "select count(*) from pg_tables where schemaname = 'public'")
  if [ "$tables" = "0" ]; then
    docker exec -i paperless-db-1 \
      pg_restore -U paperless -d paperless --single-transaction \
      < "${EXPORT_DIR}/paperless.dump"
    echo "Paperless: database restored."
  else
    echo "Paperless already has data, skipped."
  fi
  docker compose up -d
else
  echo "Paperless: export or stack directory missing, skipped."
fi

# 2. Uptime Kuma (SQLite): restore only if export exists and kuma.db is absent
if [ -s "${EXPORT_DIR}/kuma.db" ] && [ -d "${STACKS_DIR}/uptime-kuma" ]; then
  cd "${STACKS_DIR}/uptime-kuma"
  docker compose create
  files=$(docker cp uptime-kuma:/app/data - | tar -t)
  if [[ $files != *kuma.db* ]]; then
    docker cp -q "${EXPORT_DIR}/kuma.db" uptime-kuma:/app/data/kuma.db
    echo "Uptime Kuma: database restored."
  else
    echo "Uptime Kuma already has data, skipped."
  fi
  docker compose up -d
else
  echo "Uptime Kuma: export or stack directory missing, skipped."
fi

# 3. Authelia (SQLite): restore only if target file doesn't already exist
if [ -s "${EXPORT_DIR}/authelia.sqlite3" ]; then
  dest="${STACKS_DIR}/authelia/config/db.sqlite3"
  if [ ! -e "$dest" ]; then
    mkdir -p "$(dirname "$dest")"
    cp -p "${EXPORT_DIR}/authelia.sqlite3" "$dest"
    echo "Authelia: SQLite database restored."
  else
    echo "Authelia already has data, skipped."
  fi
fi

# 4. CrowdSec (SQLite): restore only if target file doesn't already exist
if [ -s "${EXPORT_DIR}/crowdsec.db" ]; then
  dest="${STACKS_DIR}/crowdsec/data/crowdsec.db"
  if [ ! -e "$dest" ]; then
    mkdir -p "$(dirname "$dest")"
    cp -p "${EXPORT_DIR}/crowdsec.db" "$dest"
    echo "CrowdSec: SQLite database restored."
  else
    echo "CrowdSec already has data, skipped."
  fi
fi

# 5. Backrest oplog (SQLite): stage as a side-by-side snapshot so you don't
# clobber an active DB; stop backrest before swapping if doing full DR.
if [ -s "${EXPORT_DIR}/backrest-oplog.sqlite" ]; then
  dest="${STACKS_DIR}/backrest/data/oplog.sqlite.restored"
  if [ ! -e "$dest" ]; then
    cp -p "${EXPORT_DIR}/backrest-oplog.sqlite" "$dest"
    echo "Backrest: staged oplog snapshot at ${dest}."
  else
    echo "Backrest staged oplog already exists, skipped."
  fi
fi

echo "Done, restore checks complete."