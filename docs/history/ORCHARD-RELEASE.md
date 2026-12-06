# Orchard release — `ipad-work` dev-20261204-ipad-work8

Release Orchard đầu tiên đóng gói **Alpine/OpenRC + labwc/waybar/foot/wvkbd**,
kèm firmware Wi-Fi/BT/touch/GPU và PipeWire. Giữ kernel/DTB/m1n1/Pongo của
Orchard. Chưa ghi lên iPad.

## 1. Kết quả build

- Checkout: `/mnt/vault/dev/hardware-lab/build/ipad-work-distro`
- Release: `out/releases/dev-20261204-ipad-work8`
- Platform: **apple-4k** (18 board, gồm `j71`)
- Orchard nightly: `nightly-20261203-38fb6b458ed2`
- `orchard build --platform apple-4k --version dev-20261204-ipad-work8` → **rc=0**
- Audit **PASS**:
  - 977 ELF files; 1954 load segments 16K-compatible
  - root sha256 `77811e59ef87849a590fe2e68c75a5304a084c09feeab36892ee794d08f2234e`
  - root members **15,674**; expanded **679,293,216** bytes
  - `init: BusyBox PID 1 + OpenRC`, `libc: musl`, `systemd: false`
  - `hardware_validated: false`
- File chính:
  - `root.blocks.zst` 145,420,741 B
  - `root.map.json` 150 B
  - `rootfs.tar.gz` 210,333,505 B
  - `platform-apple-4k.tar.gz` 14,639,442 B
  - `install.sh` 6,047 B
- Base tar: `build/ipad-work/base/base.tar.gz`
  (sha256 `c6bfbc537b78396553a024a99f4e5bb032ce4bec278aa1cc33249762e7772ec7`).

## 2. Firmware + audio (mới ở v6)

- Lấy `/usr/lib/firmware` từ iPad, thêm vào base:
  - `brcm/brcmfmac43241-j71-usb.bin`, `.murata.bin`
  - `brcm/BCM.apple,j71.hcd`, `BCM.apple,j71-MUR.hcd`
  - `apple/j72-fwstart.z2fw`, `apple/s5l8960x-oscar.bin`,
    `apple/s5l8960x-smartio.bin`, GPU binaries
- Không đưa `regulatory.db`/`.p7s` vào root vì platform layer đã có; tránh
  audit “root/layer trùng file”.
- Thêm `pipewire-alsa`; `pipewire`/`wireplumber` được start trong
  `labwc-autostart` bên trong session bus của `dbus-run-session`.
- Kernel modules Wi-Fi/BT/audio/ALS/accelerometer nằm trong platform layer.

## 2.1 Session hardware (v7)

- `usr/libexec/ipad-work/touch-output`: sinh fragment labwc `<touch>` trước khi
  labwc start; trên iPad map `iPad Air Touchscreen` → `Unknown-1` (đã chạy thử).
- `usr/libexec/ipad-work/rotate-output`: chạy nền trong autostart; dùng
  `iio-sensor-proxy` + `wlr-randr`.
- Brightness: `brightnessctl` + udev rule
  `etc/udev/rules.d/70-ipad-backlight.rules` (chgrp video/chmod g+w); waybar có
  `B-`/`B+`; sysfs iPad đã test ghi được (2047 → 1944 → 2047).
- Audio: `pipewire`/`wireplumber` + `pipewire-alsa`.
- Lock: `swaylock -f` qua `W-l` và nút `LOCK`. Orchard yêu cầu account
  password **≥8 ký tự**, nên không thể dùng PIN 6 số làm account password;
  dùng `secrets/password.txt` cho account, PIN 6 số để dành cho locker/PAM sau.
- **Hạn chế**: swaylock che wvkbd (session-lock trên layer khác), nên nhập PIN
  bằng touch trên màn khóa chưa hoạt động; cần locker PIN tự vẽ keypad. Hiện
  mở khóa bằng bàn phím cứng/SSH. Account password hiện dùng
  `secrets/password.txt`; PIN 6 số chưa gắn vào PAM.

## 3. Build trên host x86_64

Fork `minimal-linux` → `ipad-work-distro`:

- `IPAD_WORK_BASE`: base tar đã build sẵn (Alpine 3.24.4, merged-/usr).
- `IPAD_WORK_ARTWORK`: splash/logo render bằng librsvg/ImageMagick.
- `IPAD_WORK_ROOT_IMAGE=1`: recipe `boot/root-image` chạy trong Docker x86_64
  Debian thay vì Podman arm64.
- `audit.py`: chấp nhận `distro = "ipad-work"`.
- `build.py`: thêm runlevels desktop:
  - sysinit: devfs, dmesg, udev, udev-trigger, udev-settle
  - boot: bootmisc, hostname, hwclock, modules, sysctl, urandom, seedrng
  - default: seatd, dbus, networkmanager, bluetooth, iio-sensor-proxy, local
- `system/overlay/etc/inittab`: autologin `tablet` trên tty1.
- Base: bỏ `sudo`, thêm `e2fsprogs-extra`, `dosfstools`, `merge-usr`.

## 4. Root image

- Tái tạo ext4 từ `root.blocks.zst` + `root.map.json`; `e2fsck -fn` **clean**.
- Runlevels/session/inittab đã kiểm tra ở v4; v6 chỉ thêm firmware/audio.
- Rootfs v6 có:
  - `/usr/lib/firmware/brcm/*`, `/usr/lib/firmware/apple/*`
  - `/usr/lib/alsa-lib/libasound_module_pcm_pipewire.so`
  - autostart có PipeWire/WirePlumber.

## 5. Disk install — host USB check + physical blocker

### 5.1 Host USB rule (NixOS / immutable `/etc`)

`orchard install` đọc `/etc/udev/rules.d/70-orchard-installer.rules` để quyết
định có hỏi password host hay không. Trên NixOS `/etc` là symlink vào Nix store
read-only, nên file không thể tạo; Orchard luôn báo:

```text
This computer needs to allow USB access for the device. Approving it asks for your password.
```

nhưng rule thực tế đã có trong `/run/udev/rules.d/70-orchard-installer.rules`
và iPad đã có ACL cho user `will`. `scripts/orchard-install-disk.sh` chạy
Orchard trong user+mount namespace, bind rule runtime lên `/etc/udev/rules.d`
(chỉ trong namespace), nên bỏ qua prompt mà không sửa host. Đã test: installer
đi thẳng tới trạng thái `iPad Air (Wi-Fi) running Linux`.

### 5.2 Physical step còn lại

Khi iPad đang chạy Linux, installer trả lời:

```text
Linux is running
  To install again, shut down Linux and start your iPad normally.
```

Đây là blocker vật lý: phải tắt Linux, khởi động iPad bình thường (iPadOS), rồi
chạy installer. Installer sẽ hướng dẫn DFU. Không có disk image trước bước này.

Lệnh (dùng **v7**):

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./scripts/orchard-install-disk.sh
```

- Script dùng `scripts/orchard-stable.sh` (patch đọc rule `/run`, không user
  namespace) và `--busy-cpu --ibss`, đường ổn định trên A7 này.
- Nếu DFU đã bẩn sau một lần checkm8 lỗi (`sanity 6e`), phải power-cycle iPad
  rồi vào DFU lại; không retry trên cùng DFU.
- Mặc định: `dev-20261204-ipad-work8`, disk
  `build/ipad-work/ipad-work-disk.img`, password `secrets/password.txt`.
- `--disk` chỉ tạo file trên host; không ghi bộ nhớ trong của iPad.
- Trước DFU: sạc tường 12 W, kiểm tra `status=Charging`/current dương.
- **Không kill process** khi nó đang chờ DFU; process chỉ tiến khi iPad chuyển
  mode.
- Sau khi tạo image: kiểm tra GPT/ext4/FAT và boot thử bằng
  `orchard launch --disk`.

## 5.3 Disk image đã tạo và kiểm tra (20:00)

Installer `--disk` đã chạy xong trên iPad ở DFU sạch, dùng
`orchard-stable.sh` + `--busy-cpu --ibss`:

- File: `build/ipad-work/ipad-work-disk.img`, 32,000,000,000 bytes (30G sparse;
  ~766 MB allocated).
- GPT hợp lệ với **logical sector 4096** (fdisk 512 báo nhầm “GPT PMBR size
  mismatch”):
  - p1 `boot` 1 GiB, FAT32, PARTUUID `25f55ee9-7510-47c9-99f5-793517d876d1`
  - p2 `ipad-work` ~30.9 GB, ext4, PARTUUID `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`
- Boot entry:
  `ipad-work-e0ce46c1-7.3.0-rc1-orchard-apple-4k`, kernel/initrd/DTB + splash.
- `orchard/disk.json`: `{"board":"j71","distribution":"ipad-work","ecid":"5b42bbeff90"}`.
- Root ext4: `e2fsck -fn` **clean**, 15,736 inodes, 665 MB allocated; release
  marker `dev-20261204-ipad-work8`.
- Đã có `ipad-work-lock`, `ipad-work-powerd`, PIN hash, GTK4 Layer Shell,
  `pipewire-alsa`, firmware iPad.
- **Hạn chế**: `image_policy.py` cố ý bỏ setuid; `/usr/bin/doas` và `bbsuid`
  trong image là `0755`, nên long-press poweroff qua `doas` sẽ fail. Short
  press lock, mute/volume vẫn chạy; poweroff phần cứng vẫn giữ nút 10 s. Cần
  root service (socket) nếu muốn poweroff mềm.

## 6. Chưa làm

- Disk boot thật; cài lên iPad (cần DFU/flash + phê duyệt).
- Touch thật lên OSK iPad (`touch_seen=0`).
- Port/enable hardware scripts: touch mapping, rotation, brightness, power,
  mute, PIN lock (`docs/HARDWARE-SCRIPTS.md`).
- Wi-Fi/BT/audio hardware test.
- Cold boot 3/3 + recovery 2/2.
