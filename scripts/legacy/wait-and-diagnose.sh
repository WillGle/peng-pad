#!/usr/bin/env bash
# Wait for DFU, boot the read-only hardware-check RAM payload, then diagnose.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/wait-and-diagnose.log"
ORCH="$ROOT/scripts/core/orchard-stable.sh"
mkdir -p "$ROOT/logs"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }
: >"$LOG"

log "waiting for DFU (1227)"
for _ in $(seq 1 1200); do
  [ "$(usb)" = "1227" ] && break
  sleep 1
done
if [ "$(usb)" != "1227" ]; then
  log "timeout: no DFU"
  exit 1
fi

log "DFU detected; booting RAM diagnostic payload"
"$ORCH" run hardware-check --device j71 --ibss --wait 300 --busy-cpu \
  --log "$ROOT/logs/ram-diagnose-boot.log" >>"$LOG" 2>&1
log "run exited $?"

log "waiting for RAM payload SSH"
ready=0
for _ in $(seq 1 180); do
  if "$ORCH" exec --host 172.16.42.1 --ram -- true >>"$LOG" 2>&1; then ready=1; break; fi
  sleep 1
done
if [ "$ready" -ne 1 ]; then
  log "RAM payload SSH did not come up"
  exit 1
fi

log "running read-only diagnosis"
"$ROOT/scripts/recovery/ram-diagnose.sh"
log "diagnosis exited $?"
