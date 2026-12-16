#!/usr/bin/env bash
# Wait for the one physical cold-boot DFU entry, then run the whole install
# with the A7-capable --ibss route (gaster + patched iBSS/iBEC + m1n1).
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/ibss-auto-install.log"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/ibss-auto-install.lock"
if ! flock -n 9; then echo "ibss-auto-install already running" >&2; exit 0; fi
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb_product() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }

: >"$LOG"
log "waiting for a fresh DFU entry (05ac:1227)"
log "do the Power+Home cold reset now; this watchdog starts the install by itself"

deadline=$((SECONDS + 1800))
while (( SECONDS < deadline )); do
  if [[ "$(usb_product)" == "1227" ]]; then
    log "DFU detected; starting full-reset install with --ibss"
    # Keep the MFi fast-charge driver away from the DFU interface.
    timeout 10 pkexec sh -c '
      rmmod apple_mfi_fastcharge 2>/dev/null || true
      udevadm control --reload 2>/dev/null || true
      udevadm trigger --subsystem-match=usb 2>/dev/null || true
    ' >>"$LOG" 2>&1 || true
    sleep 1
    "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1
    rc=$?
    log "install-full-reset exited $rc"
    exit "$rc"
  fi
  sleep 1
done
log "timeout: no DFU entry in 30 minutes (usb=$(usb_product))"
exit 1
