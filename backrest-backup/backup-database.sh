#!/usr/bin/env bash
# Exports the databases into /opt/stacks/db-exports, where Backrest sees them.
set -euo pipefail   # stop at the first error, the last good export stays
cd /opt/stacks
mkdir -p db-exports
chmod 700 db-exports
rm -f db-exports/last-success

# Paperless-ngx (PostgreSQL)
docker exec paperless-db-1 \
  pg_dump -U paperless -Fc paperless > db-exports/paperless.tmp
mv db-exports/paperless.tmp db-exports/paperless.dump

# Uptime Kuma (SQLite)
docker exec uptime-kuma sqlite3 /app/data/kuma.db ".backup /tmp/kuma.db"
docker cp -q uptime-kuma:/tmp/kuma.db db-exports/kuma.tmp
mv db-exports/kuma.tmp db-exports/kuma.db

# Last step: only written when every export above worked
date > db-exports/last-success
echo "Database exports finished: $(date)"