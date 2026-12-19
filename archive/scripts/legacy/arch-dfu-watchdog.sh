#!/usr/bin/env bash
# Wait until the iPad is no longer running Linux, then stop the v8 launcher and
# serve the self-built Arch disk. Safe to start while the iPad is still running:
# it only acts after the device disappears or appears in recovery/DFU.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
cd "$ROOT"

log() { printf '%s %s\n' "$(date -Is)" "$*"; }
log "arch-dfu-watchdog start"

state=
idle=0
while true; do
    usb=$(lsusb -d 05ac: 2>/dev/null || true)
    if grep -q '05ac:1014' <<<"$usb"; then
        state=linux
        idle=0
    elif grep -qE '05ac:(1281|1227)' <<<"$usb"; then
        state=recovery-or-dfu
        idle=5
    elif [[ -z $usb ]]; then
        state=absent
        idle=$((idle + 1))
    else
        state=other
        idle=$((idle + 1))
    fi

    if [[ $state != "${last_state:-}" ]]; then
        log "state=$state usb=${usb:-none}"
        last_state=$state
    fi

    if [[ $state == linux ]]; then
        :
    elif [[ $state == recovery-or-dfu ]]; then
        log "iPad left Linux (recovery/DFU); switching to Arch disk"
        exec ./scripts/legacy/orchard-disk-arch.sh
    elif (( idle >= 5 )); then
        log "iPad absent for $idle polls; switching to Arch disk"
        exec ./scripts/legacy/orchard-disk-arch.sh
    fi
    sleep 2
done
