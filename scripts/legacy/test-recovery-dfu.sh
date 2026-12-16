#!/usr/bin/env bash
# Test whether iBoot can enter DFU from Recovery without buttons.
# The iPad must be unlocked and this computer trusted; orchard dfu enter then
# takes it from iOS to Recovery.  This script waits for Recovery, stops
# orchard's DFU waiter so the device is free, then asks iBoot to run "help" and
# "dfu" and records what shows up on USB.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/recovery-dfu-test.log"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/recovery-dfu-test.lock"
if ! flock -n 9; then echo "recovery-dfu-test already running" >&2; exit 0; fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb_product() {
  local d=/sys/bus/usb/devices/1-1
  cat "$d/idProduct" 2>/dev/null || true
}
mode_of() {
  orchard --json devices 2>/dev/null | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["devices"][0]["mode"] if d.get("devices") else "")' \
    2>/dev/null || true
}

: >"$LOG"
log "starting: unlock the iPad and tap Trust when asked"
orchard dfu enter --wait 300 >>"$LOG" 2>&1 &
entry=$!
log "orchard dfu enter pid $entry"

for i in $(seq 1 180); do
  p=$(usb_product)
  m=$(mode_of)
  if [ "$p" = "1281" ] || [ "$m" = "recovery" ]; then
    log "Recovery reached (idProduct=$p mode=$m); stopping the DFU waiter"
    kill "$entry" 2>/dev/null || true
    wait "$entry" 2>/dev/null || true
    sleep 2
    log "USB before commands: idProduct=$(usb_product) mode=$(mode_of)"
    log "== iBoot command: help =="
    timeout 15 orchard recovery command "help" >>"$LOG" 2>&1 || log "help failed"
    log "== iBoot command: dfu =="
    timeout 15 orchard recovery command "dfu" >>"$LOG" 2>&1 || log "dfu command failed"
    sleep 3
    log "USB after commands: idProduct=$(usb_product) mode=$(mode_of)"
    log "done"
    exit 0
  fi
  if ! kill -0 "$entry" 2>/dev/null; then
    log "orchard dfu enter exited before Recovery (mode=$m product=$p)"
    wait "$entry" 2>/dev/null || true
    exit 1
  fi
  sleep 1
done
log "timeout waiting for Recovery (mode=$(mode_of) product=$(usb_product))"
kill "$entry" 2>/dev/null || true
exit 1
