#!/usr/bin/env bash
# Read-only diagnosis of the installed system from an Orchard RAM payload.
# The RAM payload must be reachable as root at 172.16.42.1.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
LOG="$ROOT/logs/ram-diagnose.log"
ORCH="$ROOT/scripts/core/orchard-stable.sh"
HOST=172.16.42.1
mkdir -p "$ROOT/logs"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
: >"$LOG"

if ! "$ORCH" exec --host "$HOST" --ram -- true >>"$LOG" 2>&1; then
  log "RAM payload not reachable"
  exit 1
fi

log "battery/charger"
"$ORCH" exec --host "$HOST" --ram -- sh -c '
  for f in capacity status current_now voltage_now temp; do
    printf "%s=" "$f"; cat /sys/class/power_supply/battery/$f 2>/dev/null
  done
  for f in online current_max usb_type; do
    printf "lightning_%s=" "$f"; cat /sys/class/power_supply/lightning/$f 2>/dev/null
  done
' >>"$LOG" 2>&1 || true

log "read-only storage/boot inspection"
"$ORCH" exec --host "$HOST" --ram -- sh -c '
  mkdir -p /mnt/root /mnt/boot
  echo "== fsck (read-only) =="
  command -v e2fsck >/dev/null 2>&1 && e2fsck -n /dev/asp0n1p2 2>&1 | tail -25 || echo "e2fsck missing"
  echo "== blkid =="
  command -v blkid >/dev/null 2>&1 && blkid /dev/asp0n1p1 /dev/asp0n1p2 2>&1 || echo "blkid missing"
  mount -t ext4 -o ro /dev/asp0n1p2 /mnt/root 2>&1 || { echo "root mount failed"; exit 1; }
  mount -t vfat -o ro /dev/asp0n1p1 /mnt/boot 2>&1 || { echo "boot mount failed"; exit 1; }
  echo "== boot entry =="
  cat /mnt/boot/loader/entries/*.conf 2>&1
  echo "== boot files =="
  find /mnt/boot -maxdepth 5 -type f 2>/dev/null | head -30
  echo "== fstab =="
  cat /mnt/root/etc/fstab 2>&1
  echo "== polkit rule =="
  ls -l /mnt/root/etc/polkit-1/rules.d/61-tablet-network.rules 2>&1
  cat /mnt/root/etc/polkit-1/rules.d/61-tablet-network.rules 2>&1
  echo "== tablet passwd status =="
  chroot /mnt/root /usr/bin/passwd -S tablet 2>&1 || true
  echo "== journal dir =="
  ls -ld /mnt/root/var/log/journal 2>&1
  du -sm /mnt/root/var/log/journal 2>/dev/null || true
  SZ=$(du -sm /mnt/root/var/log/journal 2>/dev/null | cut -f1)
  if [ -n "${SZ:-}" ] && [ "$SZ" -le 80 ]; then
    tar -C /mnt/root/var/log -czf /tmp/journal.tgz journal 2>/dev/null && echo journal_tar_ok || echo journal_tar_fail
  else
    echo "journal too large or missing; not tarred"
  fi
  umount /mnt/boot /mnt/root 2>/dev/null || true
' >>"$LOG" 2>&1 || log "inspection step failed"

log "pulling journal"
"$ORCH" pull --host "$HOST" --ram /tmp/journal.tgz "$ROOT/logs/ram-journal.tgz" >>"$LOG" 2>&1 || log "journal pull failed"
log "done: $LOG"
