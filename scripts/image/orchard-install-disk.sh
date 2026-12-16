#!/usr/bin/env bash
# Run `orchard install --disk` on this NixOS host and this iPad Air 1.
#
# The host's /etc is read-only (NixOS), while Orchard 0.3.16 checks
# /etc/udev/rules.d/70-orchard-installer.rules. `scripts/core/orchard-stable.sh`
# already solves that with a patched Orchard copy that reads the active
# /run/udev rule. This wrapper keeps one install recipe:
#   - the v8 release and the host disk file by default
#   - --busy-cpu and --ibss, the route that has been reliable on this A7
#   - --disk only: nothing is written to the iPad's internal storage
#
# Usage:
#   scripts/image/orchard-install-disk.sh [RELEASE_INDEX] [DISK_IMAGE] [PASSWORD_FILE]
#
# The iPad must not be running Linux when the installer starts; shut Linux
# down and start the iPad normally first. A dirty DFU (checkm8 sanity 6e)
# needs a clean power cycle/DFU before this is run.
set -euo pipefail

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
checkout=$(CDPATH= cd -- "$here/../.." && pwd)

release=${1:-/mnt/vault/dev/hardware-lab/build/ipad-work-distro/out/releases/dev-20261204-ipad-work8/index.toml}
disk=${2:-/mnt/vault/dev/hardware-lab/build/ipad-work/ipad-work-disk.img}
password=${3:-$checkout/secrets/password.txt}
stable=$checkout/scripts/core/orchard-stable.sh

command -v orchard >/dev/null 2>&1 || { echo "orchard is not on PATH" >&2; exit 1; }
[ -x "$stable" ] || { echo "missing helper: $stable" >&2; exit 1; }
[ -r "$release" ] || { echo "release index not readable: $release" >&2; exit 1; }
[ -r "$password" ] || { echo "password file not readable: $password" >&2; exit 1; }
mkdir -p "$checkout/logs"
log=$checkout/logs/install-disk-$(date +%Y%m%d-%H%M%S).log

echo "Orchard:          $stable (patched /run rule)"
echo "Release:          $release"
echo "Disk image:       $disk"
echo "Run log:          $log"
echo
echo "The iPad must be in a clean DFU (a dirty checkm8 DFU fails with sanity 6e)."
echo "If it is running Linux, stop it and start the iPad normally first."
echo

"$stable" install "$release" \
    --disk "$disk" \
    --yes --ssh --wait 0 --busy-cpu --ibss \
    --password-file "$password" \
    --log "$log"
