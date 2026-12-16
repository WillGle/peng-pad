#!/usr/bin/env bash
# Wait until the iPad is reachable and battery >= MIN_CAP, then run E1 profiling.
# Usage: scripts/hardware/ipad-wait-charged.sh [min_cap] [max_minutes]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
MIN_CAP="${1:-40}"
MAX_MIN="${2:-120}"
LOG="$ROOT/logs/wait-charged.log"
mkdir -p "$ROOT/logs"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
: >"$LOG"

host_for() {
  for h in 192.168.1.104 172.16.42.1; do
    if timeout 5 ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
      -o StrictHostKeyChecking=no -o ConnectTimeout=3 "tablet@$h" true >/dev/null 2>&1; then
      echo "$h"
      return 0
    fi
  done
  return 1
}

log "waiting for iPad and battery >= ${MIN_CAP}% (max ${MAX_MIN} min)"
for i in $(seq 1 "$MAX_MIN"); do
  HOST=$(host_for || true)
  if [ -n "${HOST:-}" ]; then
    CAP=$(timeout 8 ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
      -o StrictHostKeyChecking=no -o ConnectTimeout=3 "tablet@$HOST" \
      'cat /sys/class/power_supply/battery/capacity 2>/dev/null' 2>/dev/null || echo 0)
    CAP=${CAP:-0}
    log "host=$HOST capacity=${CAP}%"
    if [ "$CAP" -ge "$MIN_CAP" ]; then
      log "battery >= ${MIN_CAP}%; running E1"
      "$ROOT/scripts/hardware/ipad-profile-jank.sh" "$HOST"
      exit $?
    fi
  else
    log "iPad unreachable (off/charging?)"
  fi
  sleep 60
done
log "timeout waiting for >= ${MIN_CAP}%; run again when charged"
exit 1
