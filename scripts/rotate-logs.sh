#!/bin/bash

set -eu

LOG_DIR="$HOME/Library/Logs"
STAMP="$(/bin/date -v-1d '+%Y-%m-%d')"
ZSTD_BIN="$(command -v zstd)"
RETENTION_DAYS="${STILLCOLOR_LOG_RETENTION_DAYS:-30}"
ROTATE_LOG_FILE="$LOG_DIR/stillcolor-logrotate.log"
STATE_DIR="$HOME/Library/Application Support/StillcolorWatchdog"
LAST_ROTATED_STAMP_FILE="$STATE_DIR/last-rotated-stamp"
RUN_MODE="${1:-scheduled}"
LOCK_DIR="$STATE_DIR/logrotate.lock"
LOCK_PID_FILE="$LOCK_DIR/pid"
LOCK_START_FILE="$LOCK_DIR/lstart"
LOCK_STALE_SECONDS="${STILLCOLOR_LOGROTATE_LOCK_STALE_SECONDS:-300}"

/bin/mkdir -p "$LOG_DIR" "$STATE_DIR"

log() {
  message="$1"
  line="$(/bin/date '+%Y-%m-%d %H:%M:%S') mode=$RUN_MODE $message"
  /bin/echo "$line" >> "$ROTATE_LOG_FILE"
  /bin/echo "$line"
}

write_state_file() {
  file="$1"
  value="$2"
  temp_file="$file.tmp.$$"
  /bin/echo "$value" > "$temp_file"
  /bin/mv "$temp_file" "$file"
}

process_lstart() {
  pid="$1"
  /bin/ps -p "$pid" -o lstart= 2>/dev/null | /usr/bin/sed 's/^[[:space:]]*//'
}

lock_age_seconds() {
  if [ ! -d "$LOCK_DIR" ]; then
    /bin/echo 0
    return
  fi

  now="$(/bin/date '+%s')"
  modified="$(/usr/bin/stat -f '%m' "$LOCK_DIR" 2>/dev/null || /bin/echo 0)"
  /bin/echo $(( now - modified ))
}

lock_is_stale() {
  if [ ! -f "$LOCK_PID_FILE" ]; then
    [ "$(lock_age_seconds)" -ge "$LOCK_STALE_SECONDS" ]
    return
  fi

  if [ ! -f "$LOCK_START_FILE" ]; then
    [ "$(lock_age_seconds)" -ge "$LOCK_STALE_SECONDS" ]
    return
  fi

  lock_pid="$(/bin/cat "$LOCK_PID_FILE" 2>/dev/null || true)"
  if ! [[ "$lock_pid" =~ ^[0-9]+$ ]]; then
    [ "$(lock_age_seconds)" -ge "$LOCK_STALE_SECONDS" ]
    return
  fi

  recorded_lstart="$(/bin/cat "$LOCK_START_FILE" 2>/dev/null || true)"
  if [ -z "$recorded_lstart" ]; then
    [ "$(lock_age_seconds)" -ge "$LOCK_STALE_SECONDS" ]
    return
  fi

  current_lstart="$(process_lstart "$lock_pid")"

  if [ -n "$current_lstart" ] && [ "$current_lstart" = "$recorded_lstart" ]; then
    return 1
  fi

  return 0
}

acquire_lock() {
  if /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
    write_state_file "$LOCK_PID_FILE" "$$"
    write_state_file "$LOCK_START_FILE" "$(process_lstart "$$")"
    trap 'release_lock' EXIT INT TERM HUP
    return 0
  fi

  if lock_is_stale; then
    /bin/rm -rf "$LOCK_DIR"
    if /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
      write_state_file "$LOCK_PID_FILE" "$$"
      write_state_file "$LOCK_START_FILE" "$(process_lstart "$$")"
      trap 'release_lock' EXIT INT TERM HUP
      return 0
    fi
  fi

  log "action=skip reason=rotation-already-in-progress"
  exit 0
}

release_lock() {
  if [ ! -f "$LOCK_PID_FILE" ] || [ ! -f "$LOCK_START_FILE" ]; then
    return 0
  fi

  owner_pid="$(/bin/cat "$LOCK_PID_FILE" 2>/dev/null || true)"
  owner_lstart="$(/bin/cat "$LOCK_START_FILE" 2>/dev/null || true)"
  current_lstart="$(process_lstart "$$")"

  if [ "$owner_pid" = "$$" ] && [ -n "$owner_lstart" ] && [ "$owner_lstart" = "$current_lstart" ]; then
    /bin/rm -rf "$LOCK_DIR"
  fi
}

already_rotated_for_stamp() {
  if [ ! -f "$LAST_ROTATED_STAMP_FILE" ]; then
    return 1
  fi

  last_rotated_stamp="$(/bin/cat "$LAST_ROTATED_STAMP_FILE")"
  [ "$last_rotated_stamp" = "$STAMP" ]
}

mark_rotated_for_stamp() {
  write_state_file "$LAST_ROTATED_STAMP_FILE" "$STAMP"
}

archive_exists_for_stamp() {
  file="$1"
  /bin/ls "$file.$STAMP" "$file.$STAMP".* "$file.$STAMP.zst" "$file.$STAMP".*.zst >/dev/null 2>&1
}

should_skip_load_catchup() {
  if [ "$RUN_MODE" != "load-catchup" ]; then
    return 1
  fi

  if [ ! -f "$LAST_ROTATED_STAMP_FILE" ]; then
    return 1
  fi

  if already_rotated_for_stamp; then
    log "action=skip reason=catchup-not-needed stamp=$STAMP"
    return 0
  fi

  return 1
}

rotate_one() {
  file="$1"

  if [ ! -f "$file" ] || [ ! -s "$file" ]; then
    return 0
  fi

  if archive_exists_for_stamp "$file"; then
    log "action=skip reason=archive-exists file=$(basename "$file") stamp=$STAMP"
    return 0
  fi

  rotated="$file.$STAMP"
  if [ -e "$rotated.zst" ] || [ -e "$rotated" ]; then
    rotated="$rotated.$(/bin/date '+%H%M%S')"
  fi

  /bin/mv "$file" "$rotated"
  : > "$file"
  "$ZSTD_BIN" -q --rm "$rotated"
  log "action=rotate file=$(basename "$file") archive=$(basename "$rotated").zst"
}

prune_old_archives() {
  if ! [[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] || [ "$RETENTION_DAYS" -lt 1 ]; then
    /bin/echo "invalid STILLCOLOR_LOG_RETENTION_DAYS: $RETENTION_DAYS" >&2
    exit 1
  fi

  /usr/bin/find "$LOG_DIR" -maxdepth 1 -type f -name 'stillcolor-*.zst' -mtime "+$((RETENTION_DAYS - 1))" -print -delete
}

acquire_lock

if should_skip_load_catchup; then
  prune_old_archives
  exit 0
fi

if already_rotated_for_stamp; then
  log "action=skip reason=stamp-already-complete stamp=$STAMP"
  prune_old_archives
  exit 0
fi

rotate_one "$LOG_DIR/stillcolor-watchdog.log"
rotate_one "$LOG_DIR/stillcolor-watchdog.launchd.log"
rotate_one "$LOG_DIR/stillcolor-watchdog.launchd.err.log"
mark_rotated_for_stamp
prune_old_archives
