#!/bin/bash
# Check Sports1 sent mail for subjects that start with "Fix this".
# Stops itself at 07:00 IST on 7 Dec 2026.
set -u
END=1796607000
ROOT="/Users/shailesh/Desktop/SportsOne"
STATE="/tmp/sports1-fixthis"
LOG="$STATE/watch.log"
mkdir -p "$STATE"
STAMP=$(TZ=Asia/Kolkata date '+%Y-%m-%d %H:%M:%S %Z')
NOW=$(date +%s)
if [ "$NOW" -ge "$END" ]; then
  echo "$STAMP WATCH_ENDED" >> "$LOG"
  launchctl bootout "gui/$(id -u)/com.sports1.fixthis" >/dev/null 2>&1 || true
  echo "$STAMP WATCH_ENDED"
  exit 0
fi
if ! mkdir "$STATE/lock" 2>/dev/null; then
  echo "$STAMP CHECK_SKIPPED_LOCKED"
  exit 0
fi
trap 'rmdir "$STATE/lock" 2>/dev/null || true' EXIT
OUT=$(python3 "$ROOT/tools/check_fix_this_mail.py" 2>&1) || OUT="CHECK_FAILED"
printf '%s %s\n' "$STAMP" "$OUT" | tee -a "$LOG"
