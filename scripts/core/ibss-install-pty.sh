#!/usr/bin/env bash
# Install Omarchy A on iPad Air 1 from a clean DFU, using the proven ibss route.
#
# Preconditions:
#   - /dev/asp0n1 on the iPad has NO partitions (iPadOS GPT already wiped).
#   - iPad is off/disconnected; you will put it in DFU when prompted.
#   - Run scripts/core/preflight-install.sh first.
#
# This script is destructive: it writes the internal storage. It asks for ERASE
# unless ASSUME_YES=1. It does NOT wipe iPadOS by itself; use the safe two-stage
# runbook in docs/reference/INSTALL-INTERNAL-SAFE.md.
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=../../lib/cpu.sh
. "$ROOT/lib/cpu.sh"
LOG="$ROOT/logs/ibss-install-pty.log"
PTYLOG=${PTYLOG:-/tmp/opencode/install-pty.log}
INDEX=${ORCHARD_INDEX:-https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.8/index.toml}
ORCHARD_BIN=${ORCHARD_BIN:-$ROOT/scripts/core/orchard-stable.sh}
# The install route must use the same exploit binary that produced PWND in
# the proven boot (0.3.15 disklog). 0.3.20 did not reach PWND on this iPad.
if [ -z "${ORCHARD_PATCHED:-}" ] && [ -x "$HOME/.local/bin/orchard-disklog" ]; then
  ORCHARD_PATCHED=$HOME/.local/bin/orchard-disklog
  export ORCHARD_PATCHED
fi
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/ibss-install-pty.lock"
if ! flock -n 9; then echo "another ibss-install-pty is running" >&2; exit 0; fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
die() { log "ERROR: $*"; exit 1; }

usb_product() {
  local d p
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    p=$(cat "$d/idProduct" 2>/dev/null || true)
    case "$p" in
      1227|1281) printf '%s\n' "$p"; return 0 ;;
    esac
  done
  return 0
}

preflight() {
  [ -x "$ORCHARD_BIN" ] || die "Orchard wrapper missing: $ORCHARD_BIN"
  [ -r "$ROOT/secrets/password.txt" ] || die "missing secrets/password.txt"
  [ -r "$ROOT/secrets/pin.txt" ] || die "missing secrets/pin.txt"
  grep -qE '^[0-9]{6}$' "$ROOT/secrets/pin.txt" || die "secrets/pin.txt must be 6 digits"
  command -v script >/dev/null 2>&1 || die "missing script (util-linux)"
  "$ORCHARD_BIN" doctor 2>&1 | grep -q 'USB access.*ready' \
    || die "Orchard USB access is not ready; run scripts/core/setup-udev.sh first"
}

: >"$LOG"
log "Omarchy A install — iPad Air 1 (j71)"
log "index:   $INDEX"
log "Orchard: $ORCHARD_BIN"
log "log:     $LOG"
log "run log: $ROOT/logs/install-pty-<timestamp>.log"
preflight

cat <<'EOF'

WARNING — this writes the iPad's internal storage and will make iPadOS
unbootable. The wipe of /dev/asp0n1 must already be done. If it is not,
stop and use docs/reference/INSTALL-INTERNAL-SAFE.md.

Rollback while Apple signs iPadOS 12.5.8/16H88:
  ./scripts/recovery/idevicerestore-reset.sh

Expected time: 10–20 minutes after DFU. Keep the USB cable connected.
EOF

if [ "${ASSUME_YES:-0}" != 1 ]; then
  printf 'Type ERASE to continue: '
  read -r ans || ans=''
  [ "$ans" = "ERASE" ] || { echo "cancelled"; exit 2; }
fi

cat <<'EOF'

DFU sequence for iPad Air 1 (Orchard's Home+Power steps):
  1. Hold Power 10–15 s to power off completely.
  2. Connect the USB data cable directly (no hub).
  3. Hold Home and Power together ~10 s.
  4. Let go of Power, keep holding Home ~10 s.
  5. Let go when the host sees 05ac:1227; the screen stays black.

Waiting for DFU now...
EOF

log "waiting for DFU (05ac:1227); do the Power+Home sequence"
deadline=$((SECONDS + 1800))
last_prod=""
while (( SECONDS < deadline )); do
  prod=$(usb_product)
  if [ "$prod" != "$last_prod" ]; then
    case "$prod" in
      1227) log "DFU detected; starting PTY install" ;;
      1281) log "Recovery 1281 detected; power-cycle and enter DFU (1227)" ;;
    esac
    last_prod=$prod
  fi
  if [ "$prod" = "1227" ]; then
    # usbcore can leave the BootROM DFU device unconfigured on this host.
    # checkra1n then waits on it forever, and after checkm8 the download-mode
    # device comes back the same way, so the Pongo upload is refused. Keep
    # selecting configuration 1 for as long as the installer runs.
    cfglog="$ROOT/logs/usb-dfu-configure-$(date +%Y%m%d-%H%M%S).log"
    cpu_housekeeping python3 "$ROOT/scripts/core/usb-dfu-configure.py" \
      --log "$cfglog" >>"$LOG" 2>&1 9>&- &
    DFU_CONFIGURE_PID=$!
    trap 'kill "$DFU_CONFIGURE_PID" 2>/dev/null || true' EXIT
    log "usb-dfu-configure started (pid $DFU_CONFIGURE_PID); log: $cfglog"
    if [ "${PIPELINE_PROFILE_PREPARED:-0}" = "1" ]; then
      log "USB profile already applied by stage 70; skipping pkexec MFi cleanup"
    elif command -v pkexec >/dev/null 2>&1; then
      log "cleaning MFi/udev (approve the password dialog if one appears)"
      timeout 10 pkexec sh -c '
        rmmod apple_mfi_fastcharge 2>/dev/null || true
        udevadm control --reload 2>/dev/null || true
        udevadm trigger --action=add --subsystem-match=usb --attr-match=idVendor=05ac 2>/dev/null || true
      ' >>"$LOG" 2>&1 || log "pkexec/MFi cleanup failed or was skipped; continuing"
    fi
    sleep 1
    runlog="$ROOT/logs/install-pty-$(date +%Y%m%d-%H%M%S).log"
    # Boot route: ORCHARD_BOOT_ROUTE=checkra1n uses checkra1n -> PongoOS ->
    # m1n1 instead of gaster/iBSS (A7 boards have no palera1n route). Default
    # stays --ibss, the route that reached PWND on 2026-12-06 20:21.
    if [ -n "${ORCHARD_BOOT_ROUTE:-}" ]; then
      route_args=(--boot "$ORCHARD_BOOT_ROUTE")
      log "boot route: $ORCHARD_BOOT_ROUTE"
    else
      route_args=(--ibss)
      log "boot route: ibss (default)"
    fi
    # Do not feed Enter into the TUI. Orchard's recovery screen treats Enter as
    # "start this attempt again"; an automatic CR turns one failure into an
    # unbounded retry loop. If a recovery prompt appears after a failure, stop
    # with Ctrl-C and recover from a cold DFU; do not press Enter.
    script -q -e -c "'$ORCHARD_BIN' install '$INDEX' --no-split --yes --ssh --wait 0 --busy-cpu ${route_args[*]} --password-file '$ROOT/secrets/password.txt' --pin-file '$ROOT/secrets/pin.txt' --log '$runlog'" "$PTYLOG" 9>&-
    rc=$?
    log "orchard install exited $rc; run log: $runlog"
    if [ "$rc" -eq 0 ]; then
      log "install returned success; boot/login and verify before removing DFU tools"
    else
      log "install failed; iPadOS may already be gone. Rollback: ./scripts/recovery/idevicerestore-reset.sh"
    fi
    exit "$rc"
  fi
  if [ "$prod" = "1281" ]; then
    log "Recovery 1281 detected; power-cycle and enter DFU (1227)"
  fi
  sleep 1
done
log "timeout: no DFU 05ac:1227 in 30 minutes"
exit 1
