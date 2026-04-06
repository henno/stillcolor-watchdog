#!/bin/bash

set -eu

WATCHDOG_LABEL="com.henno.stillcolor-watchdog"
WATCHDOG_PLIST_PATH="$HOME/Library/LaunchAgents/$WATCHDOG_LABEL.plist"
ROTATE_LABEL="com.henno.stillcolor-logrotate"
ROTATE_PLIST_PATH="$HOME/Library/LaunchAgents/$ROTATE_LABEL.plist"
ROTATE_CATCHUP_LABEL="com.henno.stillcolor-logrotate-catchup"
ROTATE_CATCHUP_PLIST_PATH="$HOME/Library/LaunchAgents/$ROTATE_CATCHUP_LABEL.plist"

if [ -f "$WATCHDOG_PLIST_PATH" ]; then
  /bin/launchctl unload "$WATCHDOG_PLIST_PATH" >/dev/null 2>&1 || true
  /bin/rm -f "$WATCHDOG_PLIST_PATH"
fi

if [ -f "$ROTATE_PLIST_PATH" ]; then
  /bin/launchctl unload "$ROTATE_PLIST_PATH" >/dev/null 2>&1 || true
  /bin/rm -f "$ROTATE_PLIST_PATH"
fi

if [ -f "$ROTATE_CATCHUP_PLIST_PATH" ]; then
  /bin/launchctl unload "$ROTATE_CATCHUP_PLIST_PATH" >/dev/null 2>&1 || true
  /bin/rm -f "$ROTATE_CATCHUP_PLIST_PATH"
fi

/bin/echo "Removed $WATCHDOG_LABEL"
/bin/echo "Removed $ROTATE_LABEL"
/bin/echo "Removed $ROTATE_CATCHUP_LABEL"
