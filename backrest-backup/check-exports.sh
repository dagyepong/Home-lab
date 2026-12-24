# Snapshot Start hook, Error Behavior: Cancel operation.
# Every file must be there, not empty and less than two hours old.
cd /stacks/db-exports || exit 1
for f in last-success paperless.dump kuma.db; do
  [ -s "$f" ] && [ -n "$(find "$f" -mmin -120)" ] && continue
  echo "Missing, empty or too old: $f"
  exit 1
done
echo "Database exports OK"