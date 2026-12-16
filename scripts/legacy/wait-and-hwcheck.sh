#!/usr/bin/env bash
# Wait for the iPad to come back, optionally launch it from DFU, then run the
# read-only baseline check. Logs under logs/.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
cd "$ROOT"
mkdir -p logs
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="logs/hwcheck-auto-$STAMP.log"
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
LIB=/nix/store/qfqamgswkdrm9klxw335dwcazlc5r2v9-libusb-1.0.29/lib
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no -o ConnectTimeout=6 tablet@172.16.42.1)
export LD_LIBRARY_PATH="$LIB"

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }

: >"$LOG"
log "waiting up to 20 min for iPad (installed 4145 or DFU 1227)"
for _ in $(seq 1 600); do
  p=$(usb)
  if [ "$p" = "1227" ]; then
    log "DFU detected; running orchard launch --ibss"
    timeout 300 orchard launch --ibss >>"$LOG" 2>&1
    log "launch exited $?"
    sleep 3
    continue
  fi
  if [ "$p" = "4145" ] && ip -br addr 2>/dev/null | grep -q '172\.16\.42'; then
    if "${SSH[@]}" 'true' >/dev/null 2>&1; then
      log "installed system reachable; running baseline"
      timeout 180 "${SSH[@]}" 'sh -s' < scripts/core/hwcheck-baseline.sh >>"$LOG" 2>&1
      log "baseline exited $?"
      log "done: $LOG"
      exit 0
    fi
  fi
  sleep 2
done
log "timeout: iPad did not appear"
exit 1
