# Stillcolor Watchdog

This repository contains a practical workaround for cases where Stillcolor is running, but macOS `enableDither` flips back to `Yes`.

This repo does not contain the Stillcolor application source code. It contains a small monitoring, recovery, and logging toolkit intended to run alongside an installed Stillcolor app.

## Goal

- poll the real macOS `enableDither` state
- log when dithering turns back on
- automatically restart Stillcolor when the state returns to `Yes`
- notify the user when recovery had to intervene or failed

## Components

- `scripts/check-dither-state.sh` returns a clear `Yes` or `No`
- `scripts/restart-stillcolor.sh` quits and reopens Stillcolor
- `scripts/stillcolor-watchdog.sh` runs one check cycle, logs the result, and recovers when needed
- `scripts/rotate-logs.sh` rotates logs at midnight and compresses them with `zstd`
- `scripts/install-launch-agent.sh` installs the `launchd` agents
- `scripts/uninstall-launch-agent.sh` removes the `launchd` agents

The watchdog sends macOS Notification Center alerts when `enableDither` returns to `Yes`, and sends a follow-up alert if the problem persists.

## Quick Start

```bash
./scripts/check-dither-state.sh
./scripts/stillcolor-watchdog.sh manual-check
./scripts/install-launch-agent.sh 15
```

## Requirements

- macOS
- an installed Stillcolor app with bundle id `com.makkuk.Stillcolor`
- `zstd` for compressed log rotation

## How It Works

1. `check-dither-state.sh` reads `ioreg` output and returns `Yes` or `No`.
2. `stillcolor-watchdog.sh` checks the current state.
3. If the state is `Yes`, `restart-stillcolor.sh` quits and reopens Stillcolor.
4. The watchdog performs a post-restart verification and logs the outcome.
5. One `launchd` agent runs the watchdog periodically, one rotates logs at midnight, and a separate load-time catch-up agent handles missed-midnight rotation on the next login or agent load.

## Install

```bash
./scripts/install-launch-agent.sh 15
```

This installs three per-user `launchd` agents:

- `com.henno.stillcolor-watchdog`
- `com.henno.stillcolor-logrotate`
- `com.henno.stillcolor-logrotate-catchup`

## Uninstall

```bash
./scripts/uninstall-launch-agent.sh
```

## Important Logs

- `~/Library/Logs/stillcolor-watchdog.log`
- `~/Library/Logs/stillcolor-watchdog.launchd.log`
- `~/Library/Logs/stillcolor-watchdog.launchd.err.log`
- `~/Library/Logs/stillcolor-logrotate.log`

## Log Rotation

- runs every day at `00:00`
- if the Mac was off or the agent was not loaded at midnight, a separate load-time catch-up agent rotates the missed day on the next login or agent load
- compressed archives are written as `*.YYYY-MM-DD.zst`
- if an archive for the same day already exists, a timestamp suffix is added
- archives older than `30` days are deleted automatically
- retention can be configured with `STILLCOLOR_LOG_RETENTION_DAYS`
- rotation is guarded so each archive date is processed at most once

The rotation agents write their own diagnostic decisions to `~/Library/Logs/stillcolor-logrotate.log`.
That file is intentionally not part of the midnight archive rotation.

## Suggested Manual Checks Around Events

```bash
./scripts/stillcolor-watchdog.sh before-sleep
./scripts/stillcolor-watchdog.sh after-wake
tail -f ~/Library/Logs/stillcolor-watchdog.log
```

The watchdog treats anything that is not unambiguously all-`No` as `Yes`, to avoid false "all good" results.

Notification title can be configured with `STILLCOLOR_NOTIFICATION_TITLE`.
Reminder interval can be configured with `STILLCOLOR_REMINDER_INTERVAL_SECONDS`.

## Limitations

- this is a workaround, not a patched build of Stillcolor itself
- if Stillcolor changes its bundle id or process name, the script defaults must be reviewed
- if `enableDither` changes very frequently or the root cause is deeper in the display stack, more event-driven diagnostics may be needed
