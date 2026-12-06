# QEMU validation — Alpine rootfs, 2026-12-04 18:19

Mục tiêu: chứng minh userland Level 1 (Alpine/OpenRC + labwc + waybar + foot/tmux
+ wvkbd + mako) tự boot và chạy được **không cần qs**, trước khi tích hợp vào
Orchard release.

## 1. Rootfs

- `/mnt/vault/dev/hardware-lab/build/ipad-work/rootfs`
- Alpine 3.24.4 aarch64, **599 MB / 393 packages** (sau khi thêm test tools).
- Thành phần chính:
  - labwc 0.20.0 + wlroots 0.20.2 (Alpine)
  - waybar 0.15.0, foot 1.27.0, wvkbd 0.19.4 (mobintl), fuzzel, swaylock, mako,
    swaybg, grim/slurp, brightnessctl
  - OpenRC, seatd, dbus, eudev, NetworkManager, BlueZ, iio-sensor-proxy,
    openssh, agetty
  - `linux-virt 6.18.66` chỉ để test QEMU; **phải bỏ** trước khi đóng gói iPad.
- Đã sửa các thiếu sót do build `apk --root --no-scripts`:
  - tạo applet symlink từ `/etc/busybox-paths.d/busybox`;
  - tạo user `tablet` (UID 1000), group `seat` (102), `render` (101),
    `messagebus` (103); thêm tablet vào seat/input/video/audio/render/wheel;
  - tạo runlevels: `sysinit` (devfs, dmesg, udev, udev-trigger, udev-settle),
    `boot` (bootmisc, hostname, hwclock, modules, seedrng, sysctl),
    `default` (seatd, dbus, networkmanager, bluetooth, iio-sensor-proxy, sshd, local);
  - `/etc/local.d/xdg-runtime.start` tạo `/run/user/1000` (0700, tablet);
  - `/etc/inittab` autologin tablet trên tty1 + ttyAMA0;
  - `.bash_profile` chạy `dbus-run-session -- labwc` với `WLR_RENDERER=pixman`.
- `dbus-run-session` là bắt buộc: waybar/mako cần session bus; nếu không,
  waybar báo `Failed to execute child process “dbus-launch”` và không hiện bar.
- wvkbd Alpine 0.19.4 **không hỗ trợ `--no-popup`** (bản Omarchy 0.20 có).
  Autostart distro đã bỏ flag này.
- labwc mặc định gles2 báo `virtio_gpu: driver missing` trong QEMU; dùng
  `WLR_RENDERER=pixman` để tránh EGL và khớp với cấu hình iPad đã đo 60 Hz.

## 2. Boot QEMU

Rootfs được đóng thành initramfs (cpio.gz 223 MB) để test userspace, không cần
disk/initramfs riêng:

```sh
qemu-system-aarch64 -M virt -cpu max -m 2048 -smp 2 \
  -kernel rootfs/boot/vmlinuz-virt \
  -initrd qemu-rootfs.cpio.gz \
  -append 'rdinit=/sbin/init console=ttyAMA0,115200 loglevel=7' \
  -device virtio-gpu-pci,xres=1536,yres=2048 \
  -device virtio-keyboard-pci -device virtio-tablet-pci \
  -display none -vnc 127.0.0.1:5 \
  -serial unix:/tmp/qemu-serial.sock,server=on,wait=off \
  -monitor unix:/tmp/qemu-mon.sock,server,nowait
```

- Ảnh chụp màn hình lấy bằng QEMU monitor `screendump`.
- Kernel/initramfs lấy từ gói `linux-virt` (chỉ test).
- Boot OpenRC thành công: `/proc`, `/run`, `/dev`, `/sys`, udev, dbus,
  bluetooth, iio-sensor-proxy, NetworkManager, seatd, sshd, local đều start.
- Lỗi còn lại: `mounting /dev/vda on /` do fstab test; đã bỏ dòng này cho lần
  boot initramfs. Bản disk image cần fstab/root đúng.

## 3. Kết quả

- **labwc pixman** chạy; **waybar** 768×52 trên output `Virtual-1`;
  **foot/tmux** maximized; **wvkbd** 54 layouts; **mako** chạy.
- Ảnh session: `docs/screenshots/qemu-rootfs-session-20261204-1819.png`.
- Ảnh OSK (gọi `kbd-toggle.sh`): `docs/screenshots/qemu-rootfs-osk-20261204-1819.png`.
- Bar QEMU: APPS/TERM/KBD/clock/USB/CPU/RAM; pin không có trong QEMU
  (`No batteries`) — trên iPad sẽ có.
- Terminal QEMU: `ipad-work:~$`, tmux status bar; OSK che bottom và foot tự
  resize đúng.
- Chưa test: disk image boot (initramfs `/dev/vda`), touch thật, rotation,
  brightness, audio, Wi-Fi/BT, GPU/PowerVR, lock/PIN.

## 4. Việc tiếp theo

1. Bỏ `linux-virt`/`mkinitfs` khỏi rootfs đóng gói; giữ `kmod` nếu cần.
2. Chown chuẩn khi đóng gói: hệ thống `root:root`, `/home/tablet`
   `1000:1000`; trả `/bin/bbsuid` về mode 4111.
3. Tích hợp rootfs vào Orchard release (fork minimal-linux hoặc payload
   `init` + `rootfs`), giữ kernel/DTB/modules/firmware của Orchard.
4. Port hardware scripts từ Omarchy: scale/rotation/brightness/power/keyboard/
   Wi-Fi/BT/audio; test trên iPad VT2 trước.
5. Lock/OSK policy: `omarchy-keyboard` hoặc daemon nhỏ; PIN lock.
6. Chỉ ghi lên iPad sau khi có disk/QEMU + rollback + pin ổn định.
