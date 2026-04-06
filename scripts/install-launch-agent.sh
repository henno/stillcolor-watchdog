#!/bin/bash

set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(/usr/bin/dirname "$0")" && pwd)"
WATCHDOG_SCRIPT="$SCRIPT_DIR/stillcolor-watchdog.sh"
ROTATE_SCRIPT="$SCRIPT_DIR/rotate-logs.sh"
LAUNCH_AGENTS_DIR="$HOME/Library/LaunchAgents"
WATCHDOG_LABEL="com.henno.stillcolor-watchdog"
WATCHDOG_PLIST_PATH="$LAUNCH_AGENTS_DIR/$WATCHDOG_LABEL.plist"
WATCHDOG_STDOUT_LOG="$HOME/Library/Logs/stillcolor-watchdog.launchd.log"
WATCHDOG_STDERR_LOG="$HOME/Library/Logs/stillcolor-watchdog.launchd.err.log"
ROTATE_LABEL="com.henno.stillcolor-logrotate"
ROTATE_PLIST_PATH="$LAUNCH_AGENTS_DIR/$ROTATE_LABEL.plist"
ROTATE_CATCHUP_LABEL="com.henno.stillcolor-logrotate-catchup"
ROTATE_CATCHUP_PLIST_PATH="$LAUNCH_AGENTS_DIR/$ROTATE_CATCHUP_LABEL.plist"
INTERVAL_SECONDS="${1:-15}"
STATE_DIR="$HOME/Library/Application Support/StillcolorWatchdog"
LAST_ROTATED_STAMP_FILE="$STATE_DIR/last-rotated-stamp"
CURRENT_STAMP="$(/bin/date -v-1d '+%Y-%m-%d')"

seed_rotation_state() {
  if [ -f "$LAST_ROTATED_STAMP_FILE" ]; then
    return 0
  fi

  /bin/mkdir -p "$STATE_DIR"

  latest_stamp="$(/bin/ls -1 "$HOME/Library/Logs"/stillcolor-*.zst 2>/dev/null | /usr/bin/grep -Eo '[0-9]{4}-[0-9]{2}-[0-9]{2}' | /usr/bin/sort | /usr/bin/tail -n 1 || true)"

  if [ -n "$latest_stamp" ]; then
    /bin/echo "$latest_stamp" > "$LAST_ROTATED_STAMP_FILE.tmp.$$"
    /bin/mv "$LAST_ROTATED_STAMP_FILE.tmp.$$" "$LAST_ROTATED_STAMP_FILE"
    return 0
  fi

  if [ ! -s "$HOME/Library/Logs/stillcolor-watchdog.log" ] && [ ! -s "$HOME/Library/Logs/stillcolor-watchdog.launchd.log" ] && [ ! -s "$HOME/Library/Logs/stillcolor-watchdog.launchd.err.log" ]; then
    /bin/echo "$CURRENT_STAMP" > "$LAST_ROTATED_STAMP_FILE.tmp.$$"
    /bin/mv "$LAST_ROTATED_STAMP_FILE.tmp.$$" "$LAST_ROTATED_STAMP_FILE"
  fi
}

/bin/mkdir -p "$LAUNCH_AGENTS_DIR" "$HOME/Library/Logs"
seed_rotation_state

/bin/cat > "$WATCHDOG_PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$WATCHDOG_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$WATCHDOG_SCRIPT</string>
    <string>launchd-interval</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>StartInterval</key>
  <integer>$INTERVAL_SECONDS</integer>
  <key>StandardOutPath</key>
  <string>$WATCHDOG_STDOUT_LOG</string>
  <key>StandardErrorPath</key>
  <string>$WATCHDOG_STDERR_LOG</string>
</dict>
</plist>
EOF

/bin/cat > "$ROTATE_PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$ROTATE_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$ROTATE_SCRIPT</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key>
    <integer>0</integer>
    <key>Minute</key>
    <integer>0</integer>
  </dict>
</dict>
</plist>
EOF

/bin/cat > "$ROTATE_CATCHUP_PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$ROTATE_CATCHUP_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$ROTATE_SCRIPT</string>
    <string>load-catchup</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF

/bin/launchctl unload "$WATCHDOG_PLIST_PATH" >/dev/null 2>&1 || true
/bin/launchctl unload "$ROTATE_PLIST_PATH" >/dev/null 2>&1 || true
/bin/launchctl unload "$ROTATE_CATCHUP_PLIST_PATH" >/dev/null 2>&1 || true
/bin/launchctl load -w "$WATCHDOG_PLIST_PATH"
/bin/launchctl load -w "$ROTATE_PLIST_PATH"
/bin/launchctl load -w "$ROTATE_CATCHUP_PLIST_PATH"

/bin/echo "Installed $WATCHDOG_LABEL with ${INTERVAL_SECONDS}s interval"
/bin/echo "Installed $ROTATE_LABEL for daily 00:00 rotation"
/bin/echo "Installed $ROTATE_CATCHUP_LABEL for missed-midnight catch-up on load"
/bin/echo "Watchdog plist: $WATCHDOG_PLIST_PATH"
/bin/echo "Rotation plist: $ROTATE_PLIST_PATH"
/bin/echo "Catch-up plist: $ROTATE_CATCHUP_PLIST_PATH"
