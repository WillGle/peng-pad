#!/usr/bin/env bash
# Restore watchdog: read-only monitor for idevicerestore + USB state.
#
#   ./scripts/hardware/restore-watchdog.sh [SECONDS]
#
# It waits for an idevicerestore process, then records:
#   - USB product/driver/autoprobe/port changes (500 ms, change-only)
#   - the last line of the newest logs/idevicerestore-*.log
#   - kernel USB/MFi/usbfs lines
#   - a heartbeat every 30 s
# and exits when idevicerestore exits or the duration ends.
#
# Logs:
#   logs/restore-watch-YYYYmmdd-HHMMSS.log
#   logs/restore-kernel-YYYYmmdd-HHMMSS.log
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT" || exit 1
mkdir -p logs

DURATION=${1:-1800}
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="logs/restore-watch-$STAMP.log"
KLOG="logs/restore-kernel-$STAMP.log"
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

state() {
  local sig="" d prod drv found=0 mfi ap pd
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    found=1
    prod=$(cat "$d/idProduct" 2>/dev/null || echo '?')
    drv=$(readlink "$d/driver" 2>/dev/null | sed 's#.*/##' || echo none)
    sig="$sig $(basename "$d"):$prod:$drv"
  done
  [ "$found" -eq 1 ] || sig=" none"
  mfi=$(awk '$1 == "apple_mfi_fastcharge" { print "loaded"; exit }' /proc/modules 2>/dev/null)
  [ -n "$mfi" ] || mfi=unloaded
  ap=$(cat /sys/bus/usb/drivers_autoprobe 2>/dev/null || echo '?')
  pd=$(cat "$(port_disable_file)" 2>/dev/null || echo '?')
  printf '%s|mfi=%s|autoprobe=%s|port_disable=%s' "$sig" "$mfi" "$ap" "$pd"
}

newest_restore_log() {
  ls -t logs/idevicerestore-*.log 2>/dev/null | head -1
}

printf '%s WATCH start duration=%ss\n' "$(now)" "$DURATION" >> "$LOG"
printf '%s kernel log: %s\n' "$(now)" "$KLOG" >> "$LOG"

prev=""
last_beat=$SECONDS
last_progress=""
pid=""
result="timeout"

while [ "$SECONDS" -lt "$DURATION" ]; do
  sig=$(state)
  ts=$(now)

  if [ "$sig" != "$prev" ]; then
    printf '%s %s\n' "$ts" "$sig" >> "$LOG"
    prev=$sig
  fi

  if [ -z "$pid" ]; then
    pid=$(pgrep -x idevicerestore 2>/dev/null | head -1 || true)
    if [ -n "$pid" ]; then
      printf '%s idevicerestore pid=%s\n' "$ts" "$pid" >> "$LOG"
    fi
  fi

  rlog=$(newest_restore_log)
  if [ -n "$rlog" ]; then
    line=$(tail -n 1 "$rlog" 2>/dev/null || true)
    if [ -n "$line" ] && [ "$line" != "$last_progress" ]; then
      printf '%s progress: %s\n' "$ts" "$line" >> "$LOG"
      last_progress=$line
    fi
  fi

  if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
    result="idevicerestore_exited"
    printf '%s WATCH result=%s\n' "$ts" "$result" >> "$LOG"
    break
  fi

  if [ $((SECONDS - last_beat)) -ge 30 ]; then
    printf '%s WATCH alive: %s\n' "$ts" "$sig" >> "$LOG"
    last_beat=$SECONDS
  fi

  sleep 0.5
done

ts=$(now)
printf '%s WATCH end result=%s\n' "$ts" "$result" >> "$LOG"
printf '%s WATCH log=%s kernel=%s\n' "$ts" "$LOG" "$KLOG" >> "$LOG"
kill "$KPID" 2>/dev/null || true
trap - EXIT INT TERM
printf 'WATCH %s: %s (kernel %s)\n' "$result" "$LOG" "$KLOG"
