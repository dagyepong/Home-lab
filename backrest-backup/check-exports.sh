#!/bin/sh
# Snapshot Start hook, Error Behavior: Cancel operation.
# Runs INSIDE the Backrest container where /home/nana/docker is mounted at /stacks:ro.
# Every required file must be there, non-empty, and less than 2 hours old.

cd /stacks/db-exports || {
  echo "Missing directory: /stacks/db-exports"
  exit 1
}

# Required files (always produced when backup-database.sh succeeds)
for f in last-success backrest-oplog.sqlite; do
  if [ -s "$f" ] && [ -n "$(find "$f" -mmin -120)" ]; then
    continue
  fi
  echo "Missing, empty, or too old: $f"
  exit 1
done

# Optional / conditional database dumps:
# If the file exists, verify it isn't empty and isn't stale (> 2 hours old).
# Move any service you actively run into the required loop above.
for f in paperless.dump kuma.db authelia.sqlite3 crowdsec.db; do
  if [ ! -e "$f" ]; then
    continue
  fi
  if [ -s "$f" ] && [ -n "$(find "$f" -mmin -120)" ]; then
    continue
  fi
  echo "Exists but empty or too old: $f"
  exit 1
done

echo "Database exports OK"