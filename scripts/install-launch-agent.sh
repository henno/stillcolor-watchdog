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
ROTATE_STDOUT_LOG="$HOME/Library/Logs/stillcolor-logrotate.launchd.log"
ROTATE_STDERR_LOG="$HOME/Library/Logs/stillcolor-logrotate.launchd.err.log"
INTERVAL_SECONDS="${1:-15}"

/bin/mkdir -p "$LAUNCH_AGENTS_DIR" "$HOME/Library/Logs"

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
  <key>StandardOutPath</key>
  <string>$ROTATE_STDOUT_LOG</string>
  <key>StandardErrorPath</key>
  <string>$ROTATE_STDERR_LOG</string>
</dict>
</plist>
EOF

/bin/launchctl unload "$WATCHDOG_PLIST_PATH" >/dev/null 2>&1 || true
/bin/launchctl unload "$ROTATE_PLIST_PATH" >/dev/null 2>&1 || true
/bin/launchctl load -w "$WATCHDOG_PLIST_PATH"
/bin/launchctl load -w "$ROTATE_PLIST_PATH"

/bin/echo "Installed $WATCHDOG_LABEL with ${INTERVAL_SECONDS}s interval"
/bin/echo "Installed $ROTATE_LABEL for daily 00:00 rotation"
/bin/echo "Watchdog plist: $WATCHDOG_PLIST_PATH"
/bin/echo "Rotation plist: $ROTATE_PLIST_PATH"
