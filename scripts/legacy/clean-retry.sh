#!/usr/bin/env bash
# Wait for a *clean* DFU cycle: the iPad must leave USB (cable unplugged at the
# iPad), then come back as 05ac:1227, then install with --busy-cpu.
# A software port reset does not clear checkm8's dirty DFU state (sanity 6e).
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/clean-retry.log"
mkdir -p "$ROOT/logs"
exec 9>"$ROOT/state/clean-retry.lock"
if ! flock -n 9; then echo "clean-retry already running" >&2; exit 0; fi
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

has_vid() {
  local want=$1 d
  for d in /sys/bus/usb/devices/*; do
    [[ "$(cat "$d/idVendor" 2>/dev/null || true)" == "05ac" ]] || continue
    [[ "$(cat "$d/idProduct" 2>/dev/null || true)" == "$want" ]] && return 0
  done
  return 1
}
has_any_apple() {
  local d
  for d in /sys/bus/usb/devices/*; do
    [[ "$(cat "$d/idVendor" 2>/dev/null || true)" == "05ac" ]] && return 0
  done
  return 1
}

log "waiting for the iPad to be unplugged at the iPad end..."
while has_any_apple; do sleep 1; done
log "iPad is gone; waiting for it to come back in DFU (05ac:1227)..."
while ! has_vid 1227; do sleep 1; done
log "clean DFU detected; starting install with --busy-cpu"
if "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1; then
  log "install script finished"
else
  log "install script failed (see log above); unplug/replug to retry"
  exit 1
fi
