#!/usr/bin/env bash
# Loads the exports from /opt/stacks/db-exports and starts the apps.
# For a new server. An app that already has data is skipped.
set -euo pipefail   # stop at the first error
stop() { echo "Stopped: $1"; exit 1; }

# Every export has to be here
cd /opt/stacks
for f in paperless.dump kuma.db; do
  [ -s "db-exports/$f" ] || stop "db-exports/$f is missing or empty."
done

# Paperless-ngx (PostgreSQL): first the database, then the app
cd /opt/stacks/paperless-ngx
docker compose up -d db
SECONDS=0
until docker exec paperless-db-1 pg_isready -q -h 127.0.0.1; do
  [ $SECONDS -lt 120 ] || stop "the Paperless database doesn't start."
  sleep 1
done
tables=$(docker exec paperless-db-1 psql -U paperless -d paperless \
  -Atc "select count(*) from pg_tables where schemaname = 'public'")
if [ "$tables" = 0 ]; then
  docker exec -i paperless-db-1 \
    pg_restore -U paperless -d paperless --single-transaction \
    < ../db-exports/paperless.dump
  echo "Paperless: database restored."
else
  echo "Paperless already has data, skipped."
fi
docker compose up -d

# Uptime Kuma (SQLite): first the file, then the app
cd /opt/stacks/uptime-kuma
docker compose create
files=$(docker cp uptime-kuma:/app/data - | tar -t)
if [[ $files != *kuma.db* ]]; then
  docker cp -q ../db-exports/kuma.db uptime-kuma:/app/data/kuma.db
  echo "Uptime Kuma: database restored."
else
  echo "Uptime Kuma already has data, skipped."
fi
docker compose up -d

echo "Done, the apps are started."