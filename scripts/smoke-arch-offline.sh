#!/usr/bin/env bash
# Use cached Alpine virt boot assets to exercise only the Arch ARM userland.
set -euo pipefail
if (( $# != 4 )); then
    echo "Usage: $0 RELEASE_DIRECTORY QEMU_BIN_DIRECTORY VIRT_KERNEL CACHED_VIRT_INITRAMFS_TREE" >&2
    exit 2
fi
release=$(realpath -e -- "$1")
qemu=$(realpath -e -- "$2")
kernel=$(realpath -e -- "$3")
source_initrd=$(realpath -e -- "$4")
export LC_ALL=C
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
mkdir -- "$scratch/initrd"
cp -a -- "$source_initrd/." "$scratch/initrd"
cd -- "$scratch/initrd"
cp -- "$release/packages.txt" arch-offline-packages
# Overwrite the previous init and package only the base runtime and this probe.
cat > init <<'SH'
#!/bin/sh
set -eu
export PATH=/usr/bin:/bin:/sbin:/usr/sbin
bb=/usr/bin/busybox
$bb mount -t devtmpfs devtmpfs /dev
exec </dev/ttyAMA0 >/dev/ttyAMA0 2>&1
$bb mount -t proc proc /proc
$bb mount -t sysfs sysfs /sys
for module in virtio_mmio virtio_blk ext4 vfat nls_cp437 nls_utf8 zram veth af_packet autofs4; do
    modprobe "$module"
done
$bb mkdir -p /newroot
for attempt in 1 2 3 4 5; do
    [ ! -b /dev/vda2 ] || break
    $bb sleep 1
done
$bb mount -t ext4 -o rw /dev/vda2 /newroot
$bb mkdir -p /newroot/opt/arch-offline-smoke
$bb cp /usr/bin/busybox /usr/lib/ld-musl-aarch64.so.1 /arch-offline-probe \
    /arch-offline-packages /newroot/opt/arch-offline-smoke/
$bb cp /arch-offline-probe.service /newroot/etc/systemd/system/
$bb ln -s ../arch-offline-probe.service /newroot/etc/systemd/system/multi-user.target.wants/
for dir in dev proc sys; do $bb mount --move "/$dir" "/newroot/$dir"; done
exec $bb switch_root /newroot /sbin/init
SH
cat > arch-offline-probe.service <<'UNIT'
[Unit]
Description=Offline Arch userland smoke probe
After=sshd.service systemd-networkd.service

[Service]
Type=simple
ExecStart=/opt/arch-offline-smoke/arch-offline-probe
StandardOutput=journal+console
StandardError=journal+console
UNIT
cat > arch-offline-probe <<'SH'
#!/bin/bash
set -euo pipefail
exec >/dev/console 2>&1
export LC_ALL=C
trap 'systemctl --no-block poweroff' EXIT
set -x
systemd-analyze verify --man=no --recursive-errors=yes multi-user.target systemd-networkd.service \
    sshd.service serial-getty@ttyGS0.service ipad-work-wifi-country.service orchard-a7-wifi.service bluetooth.service
udevadm verify /etc/udev/rules.d/{70-ipad-work-usb-serial,70-ipad-work-backlight}.rules
sshd -t
sshd -T > /run/arch-offline-sshd
for setting in 'permitrootlogin no' 'passwordauthentication yes' 'pubkeyauthentication yes' \
    'kbdinteractiveauthentication no' 'usepam yes'; do
    grep -ix "$setting" /run/arch-offline-sshd
done
systemctl is-active systemd-networkd.service sshd.service
pacman -Q | sort > /run/arch-offline-installed
sort /opt/arch-offline-smoke/arch-offline-packages > /run/arch-offline-pinned
diff -u /run/arch-offline-pinned /run/arch-offline-installed
wc -l /run/arch-offline-installed

# Private veth pair with no QEMU NIC. Keep the peer down for the first check.
ip link add usb0 type veth peer name usbpeer
for attempt in {1..20}; do
    if ip -4 addr show dev usb0 | grep -F '172.16.42.1/30'; then break; fi
    sleep 1
done
ip -4 addr show dev usb0 | grep -F '172.16.42.1/30'
ip link show dev usb0 | grep -F 'NO-CARRIER'
ip netns add usbtest
ip link set usbpeer netns usbtest
ip -n usbtest link set usbpeer up
tools=/opt/arch-offline-smoke
cat > "$tools/lease" <<'LEASE'
#!/bin/sh
[ "$1" != bound ] && exit 0
printf 'DHCP address=%s router=%s\n' "$ip" "${router:-}"
[ "$ip" = 172.16.42.2 ] && [ -z "${router:-}" ] && touch /run/arch-offline-lease
LEASE
chmod +x "$tools/lease"
ip netns exec usbtest "$tools/ld-musl-aarch64.so.1" "$tools/busybox" udhcpc \
    -i usbpeer -q -n -t 5 -T 2 -s "$tools/lease"
test -f /run/arch-offline-lease
ip -n usbtest addr add 172.16.42.2/30 dev usbpeer
timeout 5 ip netns exec usbtest bash -c '
    exec 3<>/dev/tcp/172.16.42.1/22
    IFS= read -r banner <&3
    printf "%s\n" "$banner"
    [[ $banner == SSH-2.0-* ]]
'
ip link del usb0
ip netns del usbtest
systemctl is-active multi-user.target
echo ARCH_OFFLINE_SMOKE_PASS
SH
chmod 0755 init arch-offline-probe
find bin dev etc lib newroot proc run sbin sys usr init arch-offline-probe arch-offline-probe.service arch-offline-packages -print0 |
    cpio --null --quiet --create --format=newc --owner=0:0 | gzip -n > "$scratch/initrd.gz"

disk="$release/ipad-work-arch-disk.img"
sha256sum "$kernel" "$scratch/initrd.gz"
"$qemu/qemu-img" create -f qcow2 -F raw -b "$disk" "$scratch/test.qcow2"
timeout -k 5 180 "$qemu/qemu-system-aarch64" \
    -machine virt -accel tcg -cpu cortex-a53 -m 1024 -smp 2 \
    -kernel "$kernel" -initrd "$scratch/initrd.gz" \
    -append 'console=ttyAMA0 systemd.log_color=0 systemd.unit=multi-user.target systemd.mask=getty@tty1.service systemd.mask=serial-getty@ttyAMA0.service systemd.mask=ipad-work-wifi-country.service' \
    -global virtio-mmio.force-legacy=false -display none -serial stdio -monitor none -nic none \
    -drive "file=$scratch/test.qcow2,format=qcow2,if=none,id=disk" \
    -device virtio-blk-device,drive=disk,logical_block_size=4096,physical_block_size=4096 |
    tee "$scratch/serial.log"
cd -- "$release"
sha256sum -c SHA256SUMS
grep -qx ARCH_OFFLINE_SMOKE_PASS <(tr -d '\r' < "$scratch/serial.log")
