#!/usr/bin/env bash
# Get from iOS/Recovery to DFU with a software reboot while the person holds Home.
# No Power+Home timing: iBoot resets the SoC, the boot ROM sees Home held.
# Then chain the full-reset install with the A7-capable --ibss route.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/hold-home-dfu.log"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/hold-home-dfu.lock"
if ! flock -n 9; then echo "hold-home-dfu already running" >&2; exit 0; fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
json_devices() { orchard --json devices 2>/dev/null || true; }
mode_of() {
  json_devices | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["devices"][0]["mode"] if d.get("devices") else "")' \
    2>/dev/null || true
}
usb_product() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }
wait_product() {
  local want=$1 secs=$2 i
  for i in $(seq 1 "$secs"); do
    [[ "$(usb_product)" == "$want" ]] && return 0
    sleep 1
  done
  return 1
}

: >"$LOG"
log "hold-home-dfu start (mode=$(mode_of) usb=$(usb_product))"

mode=$(mode_of)
if [[ "$mode" == "normal" ]]; then
  udid=$(json_devices | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["devices"][0].get("udid") or "")' 2>/dev/null || true)
  if [[ -z "$udid" ]]; then
    log "no UDID in normal mode; cannot enter recovery"
    exit 1
  fi
  log "asking iBoot for recovery (UDID $udid)"
  nix shell nixpkgs#libimobiledevice -c bash -c \
    "ideviceenterrecovery $udid" >>"$LOG" 2>&1 || true
  if ! wait_product 1281 40; then
    log "did not reach recovery (usb=$(usb_product) mode=$(mode_of))"
    exit 1
  fi
  log "recovery reached"
elif [[ "$mode" == "recovery" ]]; then
  log "already in recovery"
elif [[ "$mode" == "dfu" ]]; then
  log "already in DFU; skipping the Home hold"
  exec "$ROOT/scripts/legacy/install-full-reset.sh" --yes
else
  log "no usable device (mode=$mode usb=$(usb_product))"
  exit 1
fi

log "HOLD HOME NOW and keep holding until the iPad screen goes black"
log "software reboot in 45 seconds"
sleep 45

log "sending iBoot reboot (Home should be held)"
nix shell nixpkgs#libirecovery -c bash -c 'irecovery -c "reboot"' >>"$LOG" 2>&1 || true

if wait_product 1227 40; then
  log "DFU reached with Home held; starting install --ibss"
  "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1
  rc=$?
  log "install script exited $rc"
  exit "$rc"
fi

log "DFU not reached (usb=$(usb_product) mode=$(mode_of)); release Home and retry"
exit 1
