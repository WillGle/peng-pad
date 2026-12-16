#!/bin/sh
# Guest-side wipe of the iPadOS GPT on /dev/asp0n1.
#
# DESTRUCTIVE: removes the iPadOS partition table/signatures. Run only after
#   reading docs/reference/INSTALL-INTERNAL-SAFE.md and after verifying rollback.
#
# This script must run as root inside the host-backed Arch guest, NOT on the
# host, and only on /dev/asp0n1. It does not touch the other asp0n* devices.
#
# Usage (from the host, after scp):
#   ssh tablet@172.16.42.1 'sudo -S env ERASE=1 sh /tmp/wipe-asp0n1.sh' \
#     < secrets/password.txt
set -eu

[ -b /dev/asp0n1 ] || { echo "ERROR: /dev/asp0n1 not found"; exit 1; }
command -v blockdev >/dev/null 2>&1 || { echo "ERROR: blockdev missing"; exit 1; }
command -v wipefs >/dev/null 2>&1 || { echo "ERROR: wipefs missing"; exit 1; }
command -v sfdisk >/dev/null 2>&1 || { echo "ERROR: sfdisk missing"; exit 1; }

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "DRY RUN — no write will be made."
  echo "== /dev/asp0n1 before =="
  lsblk -f /dev/asp0n1 || true
  echo "== partition table =="
  sfdisk -l /dev/asp0n1 || true
  echo "DRY RUN OK: tools and device are present."
  exit 0
fi

[ "${ERASE:-0}" = "1" ] || {
  echo "REFUSING: set ERASE=1 to confirm wiping iPadOS on /dev/asp0n1."
  exit 2
}

echo "== before =="
lsblk -f /dev/asp0n1 || true

blockdev --setrw /dev/asp0n1
wipefs -a /dev/asp0n1
sfdisk --delete --force /dev/asp0n1 || true
sync

echo "== after =="
sfdisk -l /dev/asp0n1 || true
if sfdisk -l /dev/asp0n1 2>/dev/null | grep -qE '^/dev/asp0n1p'; then
  echo "ERROR: partitions still present on /dev/asp0n1"
  exit 1
fi
echo "OK: /dev/asp0n1 has no partitions; iPadOS is no longer bootable."
echo "Next: power off the guest, enter DFU, run scripts/core/ibss-install-pty.sh."
