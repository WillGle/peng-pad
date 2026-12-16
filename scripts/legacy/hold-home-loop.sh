#!/usr/bin/env bash
# While the person holds Home continuously, reboot Recovery several times.
# A warm iBoot reboot may still sample the force-DFU pin on this A7; this gives
# it several chances without asking for any button timing.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/hold-home-loop.log"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/hold-home-loop.lock"
if ! flock -n 9; then echo "hold-home-loop already running" >&2; exit 0; fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb_product() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }
mode_of() {
  orchard --json devices 2>/dev/null | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["devices"][0]["mode"] if d.get("devices") else "")' \
    2>/dev/null || true
}

: >"$LOG"
log "start mode=$(mode_of) usb=$(usb_product)"

if [[ "$(mode_of)" == "dfu" ]]; then
  log "already in DFU"
  exec "$ROOT/scripts/legacy/install-full-reset.sh" --yes
fi
if [[ "$(mode_of)" != "recovery" ]]; then
  log "not in recovery; run scripts/legacy/hold-home-dfu.sh or enter recovery first"
  exit 1
fi

log "HOLD HOME NOW and DO NOT RELEASE until DFU is reached"
for attempt in 1 2 3 4 5; do
  if [[ "$attempt" == "1" ]]; then
    log "attempt $attempt: first reboot in 20 seconds"
    sleep 20
  else
    log "attempt $attempt: reboot in 5 seconds"
    sleep 5
  fi
  log "attempt $attempt: rebooting; keep holding Home"
  nix shell nixpkgs#libirecovery -c bash -c 'timeout 6 irecovery -c "reboot"' >>"$LOG" 2>&1 || true
  for i in $(seq 1 30); do
    p=$(usb_product)
    if [[ "$p" == "1227" ]]; then
      log "DFU reached on attempt $attempt; starting install --ibss"
      "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1
      rc=$?
      log "install script exited $rc"
      exit "$rc"
    fi
    if [[ "$p" == "1281" && "$i" -ge 8 ]]; then
      log "back in recovery after attempt $attempt"
      break
    fi
    sleep 1
  done
done
log "no DFU after five software reboots (usb=$(usb_product) mode=$(mode_of))"
log "release Home; the hardware Power+Home cold reset is then required"
exit 1
