#!/bin/bash

set -u

SCRIPT_DIR="$(CDPATH= cd -- "$(/usr/bin/dirname "$0")" && pwd)"
CHECK_SCRIPT="$SCRIPT_DIR/check-dither-state.sh"
RESTART_SCRIPT="$SCRIPT_DIR/restart-stillcolor.sh"
LOG_DIR="$HOME/Library/Logs"
LOG_FILE="$LOG_DIR/stillcolor-watchdog.log"
STATE_DIR="$HOME/Library/Application Support/StillcolorWatchdog"
LOCK_DIR="$STATE_DIR/watchdog.lock"
ALERT_STARTED_FILE="$STATE_DIR/alert-started-at"
LAST_REMINDER_FILE="$STATE_DIR/last-reminder-at"
LAST_DIALOG_FILE="$STATE_DIR/last-dialog-at"
SETTLE_SECONDS="${STILLCOLOR_SETTLE_SECONDS:-3}"
REASON="${1:-periodic-check}"
NOTIFICATION_TITLE="${STILLCOLOR_NOTIFICATION_TITLE:-Stillcolor watchdog}"
REMINDER_INTERVAL_SECONDS="${STILLCOLOR_REMINDER_INTERVAL_SECONDS:-30}"
DIALOG_THROTTLE_SECONDS="${STILLCOLOR_DIALOG_THROTTLE_SECONDS:-30}"

/bin/mkdir -p "$LOG_DIR" "$STATE_DIR"

log() {
  /bin/echo "$(/bin/date '+%Y-%m-%d %H:%M:%S') reason=$REASON $*" >> "$LOG_FILE"
}

now_epoch() {
  /bin/date '+%s'
}

read_epoch_file() {
  file="$1"

  if [ -f "$file" ]; then
    /bin/cat "$file"
  fi
}

write_epoch_file() {
  file="$1"
  value="$2"
  /bin/echo "$value" > "$file"
}

notify() {
  message="$1"
  /usr/bin/osascript - "$message" "$NOTIFICATION_TITLE" <<'EOF' >/dev/null 2>&1 || true
on run argv
  display notification (item 1 of argv) with title (item 2 of argv) sound name "Glass"
end run
EOF
}

clear_alert_state() {
  /bin/rm -f "$ALERT_STARTED_FILE" "$LAST_REMINDER_FILE" "$LAST_DIALOG_FILE"
}

ensure_alert_started() {
  started_at="$(read_epoch_file "$ALERT_STARTED_FILE")"

  if [ -n "$started_at" ]; then
    /bin/echo "$started_at"
    return 1
  fi

  started_at="$(now_epoch)"
  write_epoch_file "$ALERT_STARTED_FILE" "$started_at"
  /bin/echo "$started_at"
  return 0
}

maybe_send_reminder() {
  started_at="$1"
  now="$(now_epoch)"
  last_reminder_at="$(read_epoch_file "$LAST_REMINDER_FILE")"

  if [ $(( now - started_at )) -lt "$REMINDER_INTERVAL_SECONDS" ]; then
    return 0
  fi

  if [ -n "$last_reminder_at" ] && [ $(( now - last_reminder_at )) -lt "$REMINDER_INTERVAL_SECONDS" ]; then
    return 0
  fi

  write_epoch_file "$LAST_REMINDER_FILE" "$now"
  notify "Dither on endiselt sees. Kontrolli Stillcolori ja logi."
}

maybe_show_failure_dialog() {
  message="$1"
  now="$(now_epoch)"
  last_dialog_at="$(read_epoch_file "$LAST_DIALOG_FILE")"

  if [ -n "$last_dialog_at" ] && [ $(( now - last_dialog_at )) -lt "$DIALOG_THROTTLE_SECONDS" ]; then
    return 0
  fi

  write_epoch_file "$LAST_DIALOG_FILE" "$now"
  notify "$message"
}

acquire_lock() {
  if /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
    trap 'release_lock' EXIT INT TERM HUP
    return 0
  fi

  log "state=skip action=lock-held"
  exit 0
}

release_lock() {
  /bin/rm -rf "$LOCK_DIR"
}

acquire_lock

state="$($CHECK_SCRIPT 2>&1)"
status=$?

if [ "$status" -ne 0 ]; then
  log "state=error action=none details=$(printf '%s' "$state" | /usr/bin/tr '\n' ' ')"
  exit 1
fi

log "state=$state action=check"

if [ "$state" = "No" ]; then
  clear_alert_state
  exit 0
fi

if ensure_alert_started >/dev/null; then
  notify "Dither on tagasi sees. Taaskäivitan Stillcolori."
fi

log "state=$state action=restart-stillcolor"

if ! "$RESTART_SCRIPT" >> "$LOG_FILE" 2>&1; then
  log "state=$state action=restart-failed"
  maybe_show_failure_dialog "Stillcolori taaskäivitus ebaõnnestus. Kontrolli logi."
  exit 2
fi

/bin/sleep "$SETTLE_SECONDS"

after_state="$($CHECK_SCRIPT 2>&1)"
after_status=$?

if [ "$after_status" -ne 0 ]; then
  log "state=error action=post-restart details=$(printf '%s' "$after_state" | /usr/bin/tr '\n' ' ')"
  exit 3
fi

log "state=$after_state action=post-restart-check"

if [ "$after_state" != "No" ]; then
  log "state=$after_state action=needs-manual-investigation"
  started_at="$(read_epoch_file "$ALERT_STARTED_FILE")"
  maybe_send_reminder "$started_at"
  maybe_show_failure_dialog "Dither on endiselt sees ka pärast taastamist."
  exit 4
fi

clear_alert_state

exit 0
