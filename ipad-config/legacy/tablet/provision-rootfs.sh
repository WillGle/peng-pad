#!/usr/bin/env bash
# Runs inside the host-architecture build container.
set -euo pipefail
root=/mnt/guest
mkdir "$root"
loop=$(losetup --find --show /work/root.ext4)
trap 'umount "$root" 2>/dev/null || true; losetup -d "$loop"' EXIT
mount "$loop" "$root"
cat >/tmp/pacman-arm.conf <<'CONF'
[options]
Architecture = aarch64
SigLevel = Required DatabaseOptional
DownloadUser = root
DisableSandbox
[core]
Server = https://de3.mirror.archlinuxarm.org/$arch/$repo
[extra]
Server = https://de3.mirror.archlinuxarm.org/$arch/$repo
[alarm]
Server = https://de3.mirror.archlinuxarm.org/$arch/$repo
CONF
mkdir /tmp/no-hooks
for hook in "$root"/usr/share/libalpm/hooks/*.hook; do
    ln -s /dev/null "/tmp/no-hooks/${hook##*/}"
done
ln -sf /dev/null /tmp/no-hooks/gvfsd.hook
pacman_arm=(pacman --config /tmp/pacman-arm.conf --root "$root"
    --gpgdir "$root/etc/pacman.d/gnupg" --hookdir /tmp/no-hooks)
"${pacman_arm[@]}" -Sy --noconfirm --noscriptlet \
    firefox evince thunar mousepad nm-connection-editor ristretto
"${pacman_arm[@]}" -Dk
"${pacman_arm[@]}" -Q > /work/packages.txt

"$HOST_PYTHON" /src/install-overlay.py "$root"
sed -i -E 's/^SigLevel[[:space:]]*=[[:space:]]*Never/SigLevel = Required DatabaseOptional/' "$root/etc/pacman.conf"
systemd-sysusers --root="$root"
systemd-tmpfiles --root="$root" --create --exclude-prefix=/dev --exclude-prefix=/proc --exclude-prefix=/sys --exclude-prefix=/run
/qemu-aarch64 -L "$root" "$root/usr/bin/glib-compile-schemas" --strict "$root/usr/share/glib-2.0/schemas"
/qemu-aarch64 -L "$root" "$root/usr/bin/update-desktop-database" "$root/usr/share/applications"
/qemu-aarch64 -L "$root" "$root/usr/bin/ldconfig" -r "$root"
sync -f "$root"
umount "$root"
