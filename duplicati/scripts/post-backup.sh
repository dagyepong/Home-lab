#!/usr/bin/env bash
set -Eeuo pipefail

DUMP_DIR="/dumps"

if [[ "${DUPLICATI__OPERATIONNAME:-}" != "Backup" ||
      "${DUPLICATI__PARSED_RESULT:-}" != "Success" ]]; then
    echo "Backup did not report success; keeping database dumps."
    exit 0
fi

if [[ ! -d "$DUMP_DIR" ]]; then
    echo "Dump directory not found: $DUMP_DIR" >&2
    exit 1
fi

find "$DUMP_DIR" -maxdepth 1 -type f \
    \( -name 'postgres_all.sql' -o -name 'mariadb_all.sql' \) \
    -delete

echo "Successful backup; generated database dumps cleaned up."
