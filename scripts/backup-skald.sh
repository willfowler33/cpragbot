#!/bin/bash
# Nightly Skald Postgres + MinIO backup. Scheduled via cron.
set -euo pipefail

# --- adjust these ---
BACKUP_DIR="$HOME/Library/Mobile Documents/com~apple~CloudDocs/skald-backups"  # iCloud-synced
KEEP_DAYS=30
# --------------------

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Find the Skald postgres container (name may vary; check `docker ps`)
PG_CONTAINER=$(docker ps --format '{{.Names}}' | grep -i -E 'db|postgres' | grep -i skald | head -1)
if [ -z "$PG_CONTAINER" ]; then
  PG_CONTAINER=$(docker ps --format '{{.Names}}' | grep -i postgres | head -1)
fi
if [ -z "$PG_CONTAINER" ]; then
  echo "$(date) ERROR: no postgres container running" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$BACKUP_DIR/skald-$STAMP.sql.gz"

# Dump all databases (covers Skald's DB regardless of its name)
docker exec "$PG_CONTAINER" pg_dumpall -U postgres | gzip > "$OUT"

# Sanity check: dump should not be tiny
SIZE=$(stat -f%z "$OUT")
if [ "$SIZE" -lt 10000 ]; then
  echo "$(date) WARNING: backup suspiciously small ($SIZE bytes): $OUT" >&2
fi

# MinIO file storage (uploaded PDFs/docs) — sync the data volume
MINIO_CONTAINER=$(docker ps --format '{{.Names}}' | grep -i minio | head -1)
if [ -n "$MINIO_CONTAINER" ]; then
  MOUT="$BACKUP_DIR/minio-files"
  mkdir -p "$MOUT"
  docker cp "$MINIO_CONTAINER:/data/." "$MOUT/" 2>/dev/null \
    && echo "$(date) OK: minio files synced to $MOUT" \
    || echo "$(date) WARNING: minio file sync failed" >&2
fi

# Prune old backups
find "$BACKUP_DIR" -name 'skald-*.sql.gz' -mtime +"$KEEP_DAYS" -delete

echo "$(date) OK: $OUT ($SIZE bytes)"

# Restore (reference):
#   gunzip -c skald-YYYYMMDD-HHMMSS.sql.gz | docker exec -i <pg_container> psql -U postgres
