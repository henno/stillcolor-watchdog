#!/bin/bash

set -eu

LOG_DIR="$HOME/Library/Logs"
STAMP="$(/bin/date -v-1d '+%Y-%m-%d')"
ZSTD_BIN="$(command -v zstd)"
RETENTION_DAYS="${STILLCOLOR_LOG_RETENTION_DAYS:-30}"

rotate_one() {
  file="$1"

  if [ ! -f "$file" ] || [ ! -s "$file" ]; then
    return 0
  fi

  rotated="$file.$STAMP"
  if [ -e "$rotated.zst" ] || [ -e "$rotated" ]; then
    rotated="$rotated.$(/bin/date '+%H%M%S')"
  fi

  /bin/mv "$file" "$rotated"
  : > "$file"
  "$ZSTD_BIN" -q --rm "$rotated"
  /bin/echo "rotated $(/usr/bin/basename "$file") -> $(/usr/bin/basename "$rotated").zst"
}

prune_old_archives() {
  if ! [[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] || [ "$RETENTION_DAYS" -lt 1 ]; then
    /bin/echo "invalid STILLCOLOR_LOG_RETENTION_DAYS: $RETENTION_DAYS" >&2
    exit 1
  fi

  /usr/bin/find "$LOG_DIR" -maxdepth 1 -type f -name 'stillcolor-*.zst' -mtime "+$((RETENTION_DAYS - 1))" -print -delete
}

rotate_one "$LOG_DIR/stillcolor-watchdog.log"
rotate_one "$LOG_DIR/stillcolor-watchdog.launchd.log"
rotate_one "$LOG_DIR/stillcolor-watchdog.launchd.err.log"
rotate_one "$LOG_DIR/stillcolor-logrotate.launchd.log"
rotate_one "$LOG_DIR/stillcolor-logrotate.launchd.err.log"
prune_old_archives
