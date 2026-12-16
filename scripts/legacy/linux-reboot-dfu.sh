#!/usr/bin/env bash
# The disk is already empty.  Reboot the RAM Linux while Home is held; if the
# A7 boot ROM samples it on this reset we land in DFU without the button combo.
# If DFU appears, start the real Omarchy install with the ibss route.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/linux-reboot-dfu.log"
INDEX="https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.8/index.toml"
LIB=/nix/store/qfqamgswkdrm9klxw335dwcazlc5r2v9-libusb-1.0.29/lib
export LD_LIBRARY_PATH="$LIB"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/linux-reboot-dfu.lock"
if ! flock -n 9; then echo "linux-reboot-dfu already running" >&2; exit 0; fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb_product() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }
mode_of() {
  orchard --json devices 2>/dev/null | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(d["devices"][0]["mode"] if d.get("devices") else "")' \
    2>/dev/null || true
}

: >"$LOG"
log "start mode=$(mode_of) usb=$(usb_product)"
if [[ "$(mode_of)" != "linux" ]]; then
  log "device is not in Linux mode; not rebooting"
  exit 1
fi

# Drop the host-side installer that refused because Linux is running.
pkill -f 'orchard install https://github.com/OrchardLinux/omarchy-a' 2>/dev/null || true
sleep 2

log "HOLD HOME NOW; rebooting the RAM Linux in 30 seconds"
sleep 30
log "sending reboot to the RAM Linux; keep holding Home"
timeout 15 orchard exec --host 172.16.42.1 --ram -- reboot >>"$LOG" 2>&1 || true

for i in $(seq 1 40); do
  p=$(usb_product)
  if [[ "$p" == "1227" ]]; then
    log "DFU reached from the Linux reboot"
    log "starting Omarchy install with --ibss"
    "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1
    rc=$?
    log "install-full-reset exited $rc"
    exit "$rc"
  fi
  sleep 1
done
log "no DFU after Linux reboot (usb=$(usb_product) mode=$(mode_of))"
log "the hardware Power+Home cold reset is required"
exit 1
