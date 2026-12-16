#!/usr/bin/env bash
# Build a personal tablet image from the verified Arch v3 root and boot template.
set -euo pipefail

if (( $# != 4 )); then
    echo "Usage: $0 ROOT_V3_EXT4 BOOT_TEMPLATE_IMAGE QEMU_AARCH64 OUTPUT_DIRECTORY" >&2
    exit 2
fi

workspace=$(cd -- "$(dirname -- "$0")/../.." && pwd)
rootfs=$(realpath -- "$1")
template=$(realpath -- "$2")
qemu=$(realpath -- "$3")
mkdir -p -- "$4"
output=$(realpath -- "$4")
image="$output/ipad-work-tablet.img"
if [[ -e "$image" ]]; then
    echo "Output already exists: $image" >&2
    exit 1
fi

check_hash() {
    local hash
    hash=$(sha256sum -- "$1")
    [[ ${hash%% *} == "$2" ]] || {
        echo "Unexpected hash for $1" >&2
        return 1
    }
}

root_hash=d68452d4c0e38b5fe505f64d4df63ce7d426d831846659703ba4ed5b4c5b4003
boot_hash=0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a
check_hash "$rootfs" "$root_hash"
[[ $(stat -c %s "$rootfs") == 30924603392 && $(stat -c %s "$template") == 32000000000 ]]
sfdisk --sector-size 4096 --verify "$template"
boot=$(dd if="$template" bs=1M skip=1 count=1024 status=none | sha256sum)
[[ ${boot%% *} == "$boot_hash" ]]

umask 077
stage=$(mktemp -d "$output/.tablet-build.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp --reflink=auto --sparse=always -- "$rootfs" "$stage/root.ext4"
chmod u+rw "$stage/root.ext4"

host_python=$(readlink -f "$(command -v python3)")
docker run --rm --privileged \
    --env "HOST_PYTHON=$host_python" \
    --volume "$stage:/work" \
    --volume "$workspace/ipad-config/legacy/tablet:/src:ro" \
    --volume /nix/store:/nix/store:ro \
    --volume "$qemu:/qemu-aarch64:ro" \
    archlinux:latest /bin/bash /src/provision-rootfs.sh

# A desktop automounter may also have mounted this build's loop device.
while IFS= read -r loop; do
    if findmnt -rn -S "$loop" >/dev/null; then
        udisksctl unmount -b "$loop"
    fi
done < <(losetup -j "$stage/root.ext4" -n -O NAME)
disk="$stage/ipad-work-tablet.img"
"$workspace/scripts/image/pack-tablet-image.sh" "$stage/root.ext4" "$template" "$disk"
(cd "$stage" && sha256sum ipad-work-tablet.img > SHA256SUMS)
mv -n -- "$stage/SHA256SUMS" "$stage/packages.txt" "$disk" "$output/"
printf '%s\n' "$image"
