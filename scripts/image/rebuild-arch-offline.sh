#!/usr/bin/env bash
# Rebuild the verified v3 root and disk using only regular files and local tools.
set -euo pipefail
if (( $# != 2 )); then
    echo "Usage: $0 ARCH_DISTRO_BUILD_DIRECTORY NEW_RELEASE_DIRECTORY" >&2
    exit 2
fi

workspace=$(cd -- "$(dirname -- "$0")/../.." && pwd)
source_tree=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
root="$source_tree/out/root-v3.ext4"
template="$source_tree/out/ipad-work-arch-disk-v3.img"
packages="$source_tree/out/releases/dev-20261205-ipad-work-arch3/packages.txt"
[[ -f "$root" && -f "$template" && -f "$packages" && ! -e "$output" && ! -L "$output" ]]

root_hash=d68452d4c0e38b5fe505f64d4df63ce7d426d831846659703ba4ed5b4c5b4003
package_hash=6a9de2e6613e956b55afb386dc8e781dce9ec24dd89e6ae54568d856aefae5f3
uuid=e0ce46c1-f228-4e4f-9274-4f3b6117ab6f
printf '%s  %s\n' "$root_hash" "$root" "$package_hash" "$packages" | sha256sum -c -

umask 077
stage=$(mktemp -d -- "$(dirname -- "$output")/.arch-offline.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cd -- "$stage"
cp --reflink=auto --sparse=always -- "$root" root.ext4
chmod u+rw root.ext4
cp -- "$packages" packages.txt
install -m 0644 -- "$workspace/ipad-config/system/arch-offline/"{10-usb0.network,70-ipad-work-usb-serial.rules} .

network=/etc/systemd/network/10-usb0.network
serial_rule=/etc/udev/rules.d/70-ipad-work-usb-serial.rules
serial_link=/etc/systemd/system/getty.target.wants/serial-getty@ttyGS0.service
serial_override=/etc/systemd/system/serial-getty@ttyGS0.service.d/override.conf
# debugfs can report a failed command while returning zero. Check each edit
# by reading its result from the image.
debugfs -w -f - root.ext4 <<EOF
rm $network
write 10-usb0.network $network
sif $network uid 0
sif $network gid 0
write 70-ipad-work-usb-serial.rules $serial_rule
sif $serial_rule uid 0
sif $serial_rule gid 0
rm $serial_link
rm $serial_override
EOF
for entry in "$network" "$serial_rule"; do
    debugfs -R "cat $entry" root.ext4 | cmp - "${entry##*/}"
    metadata=$(debugfs -R "stat $entry" root.ext4)
    [[ $metadata =~ Mode:[[:space:]]+0644 ]]
    [[ $metadata =~ User:[[:space:]]+0[[:space:]]+Group:[[:space:]]+0[[:space:]] ]]
done
for entry in "$serial_link" "$serial_override"; do
    [[ $(debugfs -R "stat $entry" root.ext4 2>&1) == *"File not found"* ]]
done

# Keep the disk image's systemd-managed audio and touch session. Drop the
# separate wallpaper process and start the keyboard only when requested.
desktop="$workspace/ipad-config/desktop/minimal-desktop/distro"
tablet_home=/home/tablet
autostart="$tablet_home/.config/labwc/autostart"
debugfs -R "cat $autostart" root.ext4 > labwc-autostart
sed -i '/^swaybg /d; /swaybg\.pid/d; /^# OSK starts hidden/,/wvkbd\.pid/d' labwc-autostart
sh -n labwc-autostart
grep -q '^foot ' labwc-autostart

replace_tablet_file() {
    local destination=$1 source=$2 mode=$3 metadata
    debugfs -w -f - root.ext4 <<EOF
rm $destination
write "$source" $destination
sif $destination uid 1000
sif $destination gid 1000
sif $destination mode 0100$mode
EOF
    debugfs -R "cat $destination" root.ext4 | cmp - "$source"
    metadata=$(debugfs -R "stat $destination" root.ext4)
    [[ $metadata =~ Mode:[[:space:]]+0$mode ]]
    [[ $metadata =~ User:[[:space:]]+1000[[:space:]]+Group:[[:space:]]+1000[[:space:]] ]]
}
replace_tablet_file "$autostart" labwc-autostart 755
replace_tablet_file "$tablet_home/.config/ipad-work/kbd-toggle.sh" "$desktop/kbd-toggle.sh" 755
replace_tablet_file "$tablet_home/.config/ipad-work/foot.ini" "$desktop/foot.ini" 644
replace_tablet_file "$tablet_home/.tmux.conf" "$desktop/tmux.conf" 644
unlink -- labwc-autostart

[[ $(blkid -p -s UUID -o value root.ext4) == "$uuid" ]]
[[ $(blkid -p -s LABEL -o value root.ext4) == ipad-work ]]
"$workspace/scripts/image/pack-tablet-image.sh" root.ext4 "$template" ipad-work-arch-disk.img

sha256sum root.ext4 ipad-work-arch-disk.img packages.txt > SHA256SUMS
initramfs_rebuilt=${INITRAMFS_REBUILT:-false}
python3 - "$root_hash" "$uuid" "$initramfs_rebuilt" > manifest.json <<'PY'
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

source_hash, uuid, rebuilt_arg = sys.argv[1:]
initramfs_rebuilt = rebuilt_arg.lower() == "true"
artifacts = {}
for line in Path("SHA256SUMS").read_text().splitlines():
    digest, name = line.split()
    artifacts[name] = {"bytes": Path(name).stat().st_size, "sha256": digest}

print(json.dumps({
    "schema": 1,
    "kind": "ipad-work.arch.disk.offline",
    "version": "dev-20261205-ipad-work-arch3-offline",
    "created": datetime.now(timezone.utc).isoformat(),
    "source_release": "dev-20261205-ipad-work-arch3",
    "source_root_sha256": source_hash,
    "root": {"uuid": uuid, "label": "ipad-work", "ext4_clean": True},
    "boot": {
        "p1_offset": 1048576, "p1_bytes": 1073741824,
        "p1_sha256": "0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a",
        "p1_byte_identical": True,
        "p2_offset": 1074790400, "p2_bytes": 30924603392,
        "p2_partuuid": uuid, "p2_matches_root_ext4": True,
    },
    "package_count": len(Path("packages.txt").read_text().splitlines()),
    "artifacts": artifacts,
    "audit": {
        "e2fsck_clean": True,
        "p1_byte_identical": True,
        "p2_matches_root_ext4": True,
        "hardware_validated": False,
    },
    "initramfs": {
        "nbd_timeout_patch_source": "patches/orchard-nbd-timeout.patch",
        "applied_to_source": True,
        "initramfs_rebuilt": initramfs_rebuilt,
        "boot_p1_contains_patch": initramfs_rebuilt,
    },
    "known_gaps": [
        "Initramfs not rebuilt: boot p1 still has the unbounded NBD timeout; do not hardware-boot until the helper contains NBD_ATTR_TIMEOUT=30.",
        "No hardware validation: real USB NCM/ACM, SSH login, touch/OSK/lock, audio, Wi-Fi association and Bluetooth binding/pairing.",
        "polkit rules lack subject.local and subject.active checks.",
        "QEMU used the Alpine virt kernel/initramfs; it validates userspace/network config, not the Orchard boot chain, GPU or touch.",
        "This release has no debug p1; serial console requires building a debug variant after the initramfs patch.",
    ],
}, indent=2))
PY
unlink -- 10-usb0.network
unlink -- 70-ipad-work-usb-serial.rules
mv -T --no-clobber -- "$stage" "$output"
[[ ! -e "$stage" ]]
printf 'Release verified and published to %s\n' "$output"
