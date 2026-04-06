#!/bin/bash

set -u

BUNDLE_ID="${STILLCOLOR_BUNDLE_ID:-com.makkuk.Stillcolor}"
PROCESS_NAME="${STILLCOLOR_PROCESS_NAME:-Stillcolor}"
TIMEOUT_SECONDS="${STILLCOLOR_RESTART_TIMEOUT_SECONDS:-5}"

log() {
  /bin/echo "$(/bin/date '+%Y-%m-%d %H:%M:%S') $*"
}

now_epoch() {
  /bin/date '+%s'
}

if /usr/bin/pgrep -x "$PROCESS_NAME" >/dev/null 2>&1; then
  log "requesting quit for $BUNDLE_ID"
  /usr/bin/osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true

  deadline="$(( $(now_epoch) + TIMEOUT_SECONDS ))"
  while /usr/bin/pgrep -x "$PROCESS_NAME" >/dev/null 2>&1; do
    if [ "$(now_epoch)" -ge "$deadline" ]; then
      log "forcing process exit for $PROCESS_NAME"
      /usr/bin/pkill -x "$PROCESS_NAME" >/dev/null 2>&1 || true
      break
    fi

    /bin/sleep 1
  done
fi

log "opening $BUNDLE_ID"
if ! /usr/bin/open -g -b "$BUNDLE_ID"; then
  log "open failed for $BUNDLE_ID"
  exit 1
fi

deadline="$(( $(now_epoch) + TIMEOUT_SECONDS ))"
while ! /usr/bin/pgrep -x "$PROCESS_NAME" >/dev/null 2>&1; do
  if [ "$(now_epoch)" -ge "$deadline" ]; then
    log "process did not relaunch"
    exit 1
  fi

  /bin/sleep 1
done

log "restart complete"
