#!/usr/bin/env bash
# Pull the QSG_RENDER_TIMING log from the iPad and summarize frame pacing.
# Read-only: does not restart qs, the compositor or the session.
# Usage: scripts/hardware/ipad-pull-timing.sh [host]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/logs/qs-timing-$STAMP.log"
SUMMARY="$ROOT/logs/qs-timing-$STAMP.summary.txt"
mkdir -p "$ROOT/logs"

HOST="${1:-${IPAD_HOST:-}}"
if [ -z "$HOST" ]; then
  for h in 192.168.1.104 172.16.42.1; do
    if timeout 5 ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
      -o StrictHostKeyChecking=no -o ConnectTimeout=3 "tablet@$h" true >/dev/null 2>&1; then
      HOST=$h
      break
    fi
  done
fi
if [ -z "$HOST" ]; then
  echo "iPad unreachable (Wi-Fi/USB); nothing to pull" >&2
  exit 1
fi

SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")

echo "host=$HOST"
"${SSH[@]}" 'ls -l /run/user/1000/omarchy-shell-timing.log 2>/dev/null || true'
"${SSH[@]}" 'cat /run/user/1000/omarchy-shell-timing.log' >"$LOG" 2>/dev/null || true
if [ ! -s "$LOG" ]; then
  echo "no timing log on the iPad; restart qs with QSG_RENDER_TIMING=1 first" >&2
  rm -f "$LOG"
  exit 1
fi

echo "pulled $(wc -c <"$LOG") bytes to $LOG"
python3 "$ROOT/scripts/hardware/parse-qs-timing.py" "$LOG" | tee "$SUMMARY"
echo "summary: $SUMMARY"
