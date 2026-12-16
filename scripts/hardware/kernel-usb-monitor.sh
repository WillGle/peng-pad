#!/usr/bin/env bash
# Kernel-only USB monitor. It never reads sysfs, so a device disappearing
# mid-reset cannot put it in D-state. Use it alongside the boot script when
# the sysfs-based monitor is too fragile.
#
#   ./scripts/hardware/kernel-usb-monitor.sh [SECONDS]
#
# Log: logs/kernel-usb-YYYYmmdd-HHMMSS.log
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$ROOT" || exit 1
mkdir -p logs

DURATION=${1:-1800}
LOG="logs/kernel-usb-$(date +%Y%m%d-%H%M%S).log"
: > "$LOG"

printf '%s KERNEL-MONITOR start duration=%ss\n' "$(date +%H:%M:%S)" "$DURATION" >> "$LOG"
timeout "$DURATION" journalctl -k -f -n 0 --no-pager 2>&1 \
  | grep --line-buffered -E 'usb [0-9]+-[0-9]+|apple-mfi|usbfs' >> "$LOG"
printf '%s KERNEL-MONITOR end\n' "$(date +%H:%M:%S)" >> "$LOG"
