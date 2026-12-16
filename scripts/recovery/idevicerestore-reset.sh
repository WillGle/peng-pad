#!/usr/bin/env bash
# Erase and restore iPad4,1 (iPad Air Wi-Fi, j71) with idevicerestore.
#
# DESTRUCTIVE: -e wipes the NAND. It removes Orchard/Linux, its boot entries,
# and all data, then installs the signed iOS 12.5.8 (16H88) IPSW.
#
# Usage:
#   ./scripts/recovery/idevicerestore-reset.sh [IPSW]
#
# The iPad must be in Recovery mode (05ac:1281, IBFL:1D) or DFU (05ac:1227,
# IBFL:1C). Recovery mode is preferred: it enumerates reliably, while the
# checkm8 pwned-DFU re-enumeration is what currently fails with -110.
#
# Run it in a terminal; sudo is needed for USB access and the restore.
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT" || exit 1
mkdir -p logs firmware

IPSW=${1:-$ROOT/firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw}
SHA=8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
WAIT=${WAIT:-600}
LOG="$ROOT/logs/idevicerestore-$(date +%Y%m%d-%H%M%S).log"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*"; }

AUTOPROBE=/sys/bus/usb/drivers_autoprobe
AUTOPROBE_SAVED=""
restore_autoprobe() {
  [ -n "$AUTOPROBE_SAVED" ] || return 0
  printf '%s\n' "$AUTOPROBE_SAVED" | sudo tee "$AUTOPROBE" >/dev/null 2>&1 || true
  AUTOPROBE_SAVED=""
}
trap restore_autoprobe EXIT INT TERM

[ -f "$IPSW" ] || die "IPSW not found: $IPSW"
[ "$(stat -c %s "$IPSW")" -gt 1000000000 ] || die "IPSW is too small/partial: $IPSW"

note "== idevicerestore reset =="
note "IPSW: $IPSW"
note "log:  $LOG"
note
note "This will ERASE the iPad NAND (Orchard/Linux and all data)."
note

# --- device gate -----------------------------------------------------------
find_apple() {
  local d prod
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    prod=$(cat "$d/idProduct" 2>/dev/null || true)
    case "$prod" in
      1281|1227) printf '%s %s\n' "$d" "$prod"; return 0 ;;
    esac
  done
  return 1
}

note "Put the iPad in Recovery mode (1281) or DFU (1227)."
note "Waiting up to ${WAIT}s..."
deadline=$((SECONDS + WAIT))
dev="" prod=""
while [ "$SECONDS" -lt "$deadline" ]; do
  if found=$(find_apple); then
    dev=${found%% *}
    prod=${found##* }
    break
  fi
  sleep 1
done
[ -n "$dev" ] || die "no Apple 1281/1227 device after ${WAIT}s"

serial=$(cat "$dev/serial" 2>/dev/null || true)
note "device: $dev product=$prod"
note "serial: $serial"

MODE=()
case "$prod" in
  1281)
    note "Recovery mode detected; using idevicerestore -R (restore from Restore mode)."
    MODE=(-R)
    ;;
  1227)
    note "DFU mode detected; using normal DFU restore (no -R)."
    note "If this fails at USB enumeration, power cycle to Recovery 1281 and rerun."
    ;;
  *) die "unexpected product $prod" ;;
esac

# --- integrity -------------------------------------------------------------
note
note "Verifying IPSW SHA-256 (about 2.8 GB, can take a few seconds)..."
got=$(sha256sum "$IPSW" | awk '{print $1}')
if [ "$got" != "$SHA" ]; then
  die "IPSW SHA-256 mismatch: got $got, expected $SHA"
fi
note "SHA-256 OK"

# --- confirmation ----------------------------------------------------------
if [ "${ASSUME_YES:-0}" != 1 ]; then
  printf 'Type ERASE to wipe NAND and restore iOS 12.5.8: '
  read -r ans || true
  [ "$ans" = "ERASE" ] || die "cancelled"
fi

# --- usbmuxd is required for the restore ramdisk / ASR --------------------
# libirecovery handles DFU/Recovery, but once the device boots the restore
# ramdisk (05ac:12ab) idevicerestore connects to ASR on port 12345 through
# usbmuxd. Without it the log stalls at "Waiting for device to enter restore
# mode", then the device times out back to Recovery. This was the 16:49/16:55
# failure; 17:01 succeeded after usbmuxd.service was started.
if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
  note "usbmuxd: active"
else
  note "usbmuxd: starting (required for ASR port 12345)"
  sudo systemctl start usbmuxd.service || die "could not start usbmuxd.service"
fi

# --- MFi must not own the interface ---------------------------------------
# libirecovery/usbfs needs the device; apple_mfi_fastcharge can claim it.
# The restore-mode device re-enumerates (1281 -> 12ab -> ...); udev re-binds
# MFi each time unless probing is disabled. This was the 16:49 failure:
# idevicerestore waited for restore mode while 12ab had apple-mfi-fastcharge.
if readlink "$dev/driver" 2>/dev/null | grep -q 'apple-mfi-fastcharge'; then
  printf '%s\n' "$(basename "$dev")" \
    | sudo tee /sys/bus/usb/drivers/apple-mfi-fastcharge/unbind >/dev/null 2>&1 || true
fi
sudo modprobe -r apple_mfi_fastcharge 2>/dev/null || true
AUTOPROBE_SAVED=$(cat "$AUTOPROBE" 2>/dev/null || echo 1)
printf '0\n' | sudo tee "$AUTOPROBE" >/dev/null || die "could not set drivers_autoprobe=0"
note "autoprobe: $(cat "$AUTOPROBE" 2>/dev/null) (was $AUTOPROBE_SAVED)"

# --- locate idevicerestore -------------------------------------------------
IDR=$(nix-shell -p idevicerestore --run 'command -v idevicerestore' 2>/dev/null | tail -1)
[ -x "$IDR" ] || die "idevicerestore not found via nix-shell"
note "idevicerestore: $IDR"

# --- restore ---------------------------------------------------------------
note
note "Starting restore $(date -Is)"
set +e
sudo "$IDR" -e -y "${MODE[@]}" --logfile="$LOG" "$IPSW"
rc=$?
set -e
note
note "idevicerestore exited $rc $(date -Is)"
note "log: $LOG"
exit "$rc"
