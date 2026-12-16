#!/usr/bin/env bash
# Continuous, read-only experiment monitor.
#
# Samples only cached sysfs attributes (idVendor/idProduct/driver), /proc/modules,
# autoprobe and port-disable. It never reads the USB serial attribute and never
# opens the device, because a wedged -110 device can put that read in D-state
# where even `timeout` cannot kill it. Serial/PWND information is taken from the
# kernel log instead.
#
#   ./scripts/hardware/experiment-monitor.sh [SECONDS]
#
# Logs:
#   logs/experiment-monitor-YYYYmmdd-HHMMSS.log
#   logs/experiment-kernel-YYYYmmdd-HHMMSS.log
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT" || exit 1
mkdir -p logs

DURATION=${1:-1800}
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="logs/experiment-monitor-$STAMP.log"
KLOG="logs/experiment-kernel-$STAMP.log"
PORT_DISABLE=/sys/devices/pci0000:00/0000:00:08.1/0000:65:00.3/usb1/1-0:1.0/usb1-port1/disable

: > "$LOG"
: > "$KLOG"

journalctl -k -f -n 0 --no-pager 2>&1 \
  | grep --line-buffered -E 'usb [0-9]+-[0-9]+|apple-mfi|usbfs' >> "$KLOG" &
KPID=$!
trap 'kill "$KPID" 2>/dev/null || true' EXIT INT TERM

now() { date +%H:%M:%S.%3N; }

port_disable_file() {
  local d
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    if [ -e "$d/port" ]; then
      printf '%s/disable\n' "$(readlink -f "$d/port")"
      return 0
    fi
  done
  printf '%s\n' "$PORT_DISABLE"
}

# Only cached attributes here: no serial, no usbfs open, no lsusb.
state() {
  local sig="" d prod drv found=0
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    found=1
    prod=$(cat "$d/idProduct" 2>/dev/null || echo '?')
    drv=$(readlink "$d/driver" 2>/dev/null | sed 's#.*/##' || echo none)
    sig="$sig $(basename "$d"):$prod:$drv"
  done
  [ "$found" -eq 1 ] || sig=" none"
  local mfi ap pd pd_path
  mfi=$(awk '$1 == "apple_mfi_fastcharge" { print "loaded"; exit }' /proc/modules 2>/dev/null)
  [ -n "$mfi" ] || mfi=unloaded
  ap=$(cat /sys/bus/usb/drivers_autoprobe 2>/dev/null || echo '?')
  pd_path=$(port_disable_file)
  pd=$(cat "$pd_path" 2>/dev/null || echo '?')
  printf '%s|mfi=%s|autoprobe=%s|port_disable=%s' "$sig" "$mfi" "$ap" "$pd"
}

last_serial() {
  grep -a 'SerialNumber:' "$KLOG" 2>/dev/null | tail -1 | sed 's/.*SerialNumber: //' || true
}

start=$(date -Is)
printf '%s MONITOR start duration=%ss host_boot=%s\n' "$(now)" "$DURATION" "$start" >> "$LOG"
printf '%s kernel log: %s\n' "$(now)" "$KLOG" >> "$LOG"
boot_ser=$(journalctl -k -n 100 --no-pager 2>/dev/null | grep 'SerialNumber:' | tail -1 | sed 's/.*SerialNumber: //' || true)
printf '%s initial_serial: %s\n' "$(now)" "${boot_ser:-unknown}" >> "$LOG"

prev=""
last_beat=$SECONDS
pwn_reported=0
result="timeout"

while [ "$SECONDS" -lt "$DURATION" ]; do
  sig=$(state)
  ts=$(now)
  ser=$(last_serial)

  if [ "$sig" != "$prev" ]; then
    printf '%s %s serial=%s\n' "$ts" "$sig" "${ser:-unknown}" >> "$LOG"
    prev=$sig
  fi

  case "$sig" in
    *":4145:"*|*":1014:"*)
      result="system_usb_present"
      printf '%s MONITOR result=%s\n' "$ts" "$result" >> "$LOG"
      break
      ;;
  esac

  case "$ser" in
    *PWND:*)
      if [ "$pwn_reported" -eq 0 ]; then
        printf '%s MONITOR result=pwned_dfu (continuing)\n' "$ts" >> "$LOG"
        pwn_reported=1
        result="pwned_dfu"
      fi
      ;;
  esac

  if [ $((SECONDS - last_beat)) -ge 30 ]; then
    printf '%s MONITOR alive: %s\n' "$ts" "$sig" >> "$LOG"
    last_beat=$SECONDS
  fi

  sleep 0.5
done

ts=$(now)
printf '%s MONITOR end result=%s last_serial=%s\n' "$ts" "$result" "$(last_serial)" >> "$LOG"
printf '%s MONITOR log=%s kernel=%s\n' "$ts" "$LOG" "$KLOG" >> "$LOG"
kill "$KPID" 2>/dev/null || true
trap - EXIT INT TERM
printf 'MONITOR %s: %s (kernel %s)\n' "$result" "$LOG" "$KLOG"
