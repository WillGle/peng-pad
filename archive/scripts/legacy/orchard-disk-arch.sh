#!/usr/bin/env bash
# Serve the self-built Arch disk image to the iPad. Refuses while the iPad is
# running Linux, because stopping the old launcher would pull the live disk.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
cd "$ROOT"
IMG=/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img
OLD_UNITS=(orchard-disk-v8 orchard-disk-arch)
NEW_UNIT=orchard-disk-arch
LOG=logs/launch-disk-arch-v3.log

[[ -f $IMG ]] || { echo "missing image: $IMG" >&2; exit 1; }

mode=$(orchard --json devices 2>/dev/null | sed -n 's/.*"mode":"\([^"]*\)".*/\1/p' | head -1 || true)
if [[ $mode == linux ]]; then
    echo "iPad is running Linux. Power it off (hold Power 10-15 s) first." >&2
    exit 1
fi

# If an old launcher is active, stop it only after the tablet is no longer
# using the disk. A DFU/recovery/no-device mode is safe.
for unit in "${OLD_UNITS[@]}"; do
    if systemctl --user is-active --quiet "$unit.service"; then
        systemctl --user stop "$unit.service"
    fi
done
for p in /proc/[0-9]*; do
    for fd in "$p"/fd/*; do
        target=$(readlink "$fd" 2>/dev/null || true)
        case $target in
        *ipad-work-disk.img|*ipad-work-arch-disk.img|*ipad-work-arch-disk-v3.img)
            echo "image is still open by ${p##*/}: $target" >&2
            exit 1
            ;;
        esac
    done
done

systemctl --user reset-failed "$NEW_UNIT.service" 2>/dev/null || true
systemd-run --user --unit="$NEW_UNIT" --collect \
    --working-directory="$PWD" \
    --description='Orchard Arch disk launcher' \
    -- bash -lc "exec ./scripts/core/orchard-stable.sh launch --disk '$IMG' --busy-cpu --ibss --wait 0 --log '$LOG' >> logs/launch-disk-arch-v3.out 2>&1"
sleep 1
systemctl --user --no-pager --full status "$NEW_UNIT.service" 2>&1 | head -12
echo
echo "Image: $IMG"
echo "Log:   $PWD/logs/launch-disk-arch-v3.out"
echo "Next:  put the iPad into DFU; the service boots the Arch image automatically."
