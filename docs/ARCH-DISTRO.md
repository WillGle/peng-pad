# `ipad-work` bản Arch — tự phát triển distro, không dùng userland Orchard

> The [agent handoff](AGENT-PROMPT-IPAD-BOOT.md) identifies the current low-memory
> test image. This page documents the earlier v3 builds and their validation.

Cập nhật: 2026-12-04 21:20. Tài liệu này là kế hoạch + trạng thái build cho
hướng mới: **giữ lớp hardware-enablement đã kiểm chứng của Orchard, thay toàn
bộ userland bằng Arch Linux ARM + systemd + labwc + bộ script của `ipad-work`**.

The newer [Tablet Edition](TABLET-EDITION.md) builds on the verified v3
rootfs and packages a touch launcher, browser, reader, and file utilities.

## Bàn giao image v3 offline

Release `../build/arch-distro/out/releases/dev-20261205-ipad-work-arch3-offline/`
gồm `root.ext4`, `ipad-work-arch-disk.img`, `manifest.json`, `SHA256SUMS`
và danh sách 406 gói v3. Root ext4 giữ UUID
`e0ce46c1-f228-4e4f-9274-4f3b6117ab6f` và label `ipad-work`.

```sh
scripts/rebuild-arch-offline.sh ../build/arch-distro \
  ../build/arch-distro/out/releases/arch3-offline-rebuild
(cd ../build/arch-distro/out/releases/arch3-offline-rebuild && sha256sum -c SHA256SUMS)
```

Script yêu cầu thư mục đầu ra mới và dùng `debugfs` trên bản sao thưa của
`root-v3.ext4` đã khớp SHA-256. GPT 4 KiB và p1 lấy từ disk v3 sau khi kiểm
tra GPT và hash p1 đã pin. Sau khi ghép, script so từng byte của p1 với
template và p2 với root mới, rồi công bố thư mục release. Các lần rebuild
có thể khác checksum root/disk do timestamp inode của ext4.

`systemd-networkd` cấu hình `172.16.42.1/30` khi chưa có carrier và cấp
`172.16.42.2` qua DHCP. Pool cũ trỏ vào địa chỉ dành riêng của server.
USB chỉ cấp địa chỉ cùng subnet. Udev yêu cầu `serial-getty@ttyGS0.service`
khi thiết bị xuất hiện và dùng cấu hình agetty của template systemd.
Kết quả kiểm thử và các giới hạn được ghi trong [TEST-PLAN.md](TEST-PLAN.md).

## Checkpoint Arch v3 — 2026-12-05

`ipad-work` là distro Arch Linux ARM cá nhân cho iPad Air 1. Bản v3 là
mốc hiện tại cho phần rootfs, desktop và dịch vụ hệ thống. Kernel, DTB,
firmware và phân vùng boot hiện lấy từ lớp hỗ trợ phần cứng của Orchard.

- Artifact nằm trong `../build/arch-distro/` tính từ gốc workspace `ipad-jb`.
  Disk image là `out/ipad-work-arch-disk-v3.img`, rootfs là `out/root-v3.ext4`.
  Manifest, checksum và audit nằm trong `out/releases/dev-20261205-ipad-work-arch3/`.
- Theo checkpoint trong [`goal.md`](../goal.md), v3 đã vào console trên máy
  thật một lần và bản sửa touch đã được xác nhận. USB networking và SSH
  vẫn chưa được xác nhận trên v3.
- Checkpoint khôi phục trong [`goal.md`](../goal.md) thay cho các bước chạy
  trên máy thật ở mục 8. Tiếp tục kiểm tra source và artifact trên host.
- Đối chiếu lại trên host: `root-v3.ext4` khớp checksum và qua `e2fsck -fn`.
  Phân vùng boot (p1) của disk image khớp manifest, nhưng toàn disk image
  lệch checksum và nội dung p2 khác rootfs đã lưu. Dùng `root-v3.ext4` làm
  mốc v3 đã xác minh cho phần userland.

Từ gốc workspace, kiểm tra checksum và filesystem ở chế độ chỉ đọc:

```sh
(cd ../build/arch-distro && sha256sum -c out/releases/dev-20261205-ipad-work-arch3/SHA256SUMS)
e2fsck -fn ../build/arch-distro/out/root-v3.ext4
PYTHONDONTWRITEBYTECODE=1 python3 tests/test_ipad_work.py
```

## 1. Quyết định

- **Không dùng userland Orchard/Omarchy** (qs/Quickshell, meta-package
  `omarchy-a`, Firefox/Omarchy shell). Đây là nút thắt UX đã đo: qs panel ~5 fps,
  startup 60–90 s, RSS 180–295 MB; người dùng đã từ chối.
- **Vẫn dùng boot chain/kernel/DTB/firmware/GPU của Orchard như dependency
  hardware**, có pin SHA-256. Không tự viết BootROM/iBSS/iBEC/m1n1/U-Boot; đó là
  Level 2/3, rủi ro cao và không cần để có distro Arch chạy được.
- Distro mới là của mình: rootfs Arch Linux ARM, systemd, dịch vụ, session,
  lock/powerd, build script, audit, test và disk image.
- Tên distro giữ `ipad-work`; release Arch đầu tiên dự kiến
  `dev-20261204-ipad-work-arch1`.

```text
DFU → checkm8/gaster → iBSS/iBEC → m1n1
    → Orchard p1 (kernel 7.3.0-rc1 + initrd + DTB + firmware/wifi/audio layer)
    → p2 ext4: Arch Linux ARM + systemd + labwc + ipad-work
```

## 2. Vì sao không dùng Orchard làm distro

| Vấn đề | Bằng chứng |
|---|---|
| qs/Quickshell nặng | RSS 180–295 MB, idle 12–25% CPU lúc cao, startup 60–90 s |
| panel ~5 fps | `docs/OPTIMIZATION.md`, `docs/COMPOSITOR-PATH.md` |
| Meta-package kéo dependencies | `omarchy-a` kéo qs, Firefox, Folio, Omarchy shell |
| Rolling update khó pin | Qt/Mesa/GPU experimental dễ mismatch |
| Userland không cần cho remote-work | SSH/tmux/mosh + labwc là đủ; app nặng chạy remote |

Orchard vẫn có giá trị ở lớp dưới: kernel A7, DTB, firmware Wi-Fi/BT/touch/GPU,
UCM audio, systemd generator cho Wi-Fi. Ta dùng đúng lớp đó, không dùng shell.

## 3. Input đã pin

| Input | Giá trị |
|---|---|
| Arch Linux ARM aarch64 base | `https://de3.mirror.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz` |
| Base SHA-256 | `42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319` |
| Base size | 829,367,415 bytes (791 MiB), giải nén ~2.1 GiB |
| Orchard release | `dev-20261204-ipad-work8` |
| Platform layer | `platform-apple-4k.tar.gz`, SHA-256 `3ad90fda3850839992aec407b6ac3c2f7ae75fe062a16d2d53933c22a235d498` |
| Kernel | `7.3.0-rc1-orchard-apple-4k` |
| Firmware phụ | `ipad-config/firmware.tar.gz`, SHA-256 `5e460e96451849c6234029118287fe858c67203844da99724d8282dbae146976` |
| Boot p1 | copy nguyên từ `ipad-work-disk.img.before-localmount` (GPT + FAT32 + entry `root=PARTUUID=e0ce46c1-...`) |
| Root PARTUUID | `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f` |
| Disk image | 32,000,000,000 bytes; p1 1 GiB; p2 30,924,603,392 bytes |

Base đã tải và giải nén tại
`build/arch-distro/cache/ArchLinuxARM-aarch64-latest.tar.gz` và
`build/arch-distro/work/rootfs` (chưa phải image cuối).

## 4. Thành phần userland

### 4.1 Hệ thống

- Arch Linux ARM aarch64, systemd (không OpenRC).
- `systemd-networkd` cho `usb0` (172.16.42.1/30 + DHCP server nội bộ).
- `NetworkManager` cho Wi-Fi; `usb0` để unmanaged để không tranh chấp.
- `sshd` (OpenSSH) + `serial-getty@ttyGS0` + `getty@tty1` autologin.
- `seatd`, `polkit`, `iio-sensor-proxy`, `bluetooth`, `pipewire`,
  `wireplumber`, `zram-generator`.
- User `tablet` (uid 1000), nhóm `wheel,audio,video,input,render,seat`;
  password lấy từ `secrets/password.txt`; root khoá.

### 4.2 Desktop

- `labwc` (pixman trước, gles2/Zink sau), `waybar`, `foot` + `tmux`, `mako`,
  `swaybg`, `fuzzel`.
- `wvkbd` build từ source (AUR `wvkbd`, upstream `git.sr.ht/~proycon/wvkbd`) vì
  Arch ARM không có binary package. Binary đặt ở `/usr/local/bin/wvkbd-mobintl`;
  `kbd-toggle.sh` điều khiển bằng SIGUSR1/SIGUSR2.
- `ipad-work-lock`: PIN 6 số, PBKDF2-SHA256, GTK4 + `gtk4-layer-shell`.
- `ipad-work-powerd`: power/mute/volume qua evdev; long-press power gọi
  `systemctl poweroff` (không dùng `doas` — bài học từ Alpine setuid bị strip).
- `arch-ipad-rotate-output` (iio-sensor-proxy) + `touch-output`.
- Audio: PipeWire/WirePlumber + UCM `Orchard/ipad-air` từ platform layer.
- GPU: bắt đầu pixman; `vulkan-powervr` + Mesa có sẵn trong Arch ARM để thử
  gles2/Zink sau khi desktop chạy ổn định.

### 4.3 Package chính

```text
labwc waybar foot mako wtype seatd polkit networkmanager wpa_supplicant
bluez bluez-utils pipewire pipewire-pulse wireplumber alsa-ucm-conf alsa-utils
iio-sensor-proxy openssh tmux mosh sudo python python-gobject python-evdev
python-dbus python-pyudev gtk4 gtk4-layer-shell wlr-randr brightnessctl
swaybg fuzzel swaylock zram-generator wireless-regdb iw mesa vulkan-powervr
vulkan-icd-loader noto-fonts ttf-dejavu fontconfig
```

Build deps cho wvkbd: `gcc make pkgconf git scdoc wayland wayland-protocols
libxkbcommon pango cairo`; sau build sẽ bỏ các package build-only.

## 5. Build pipeline

Chạy trên host x86_64, không cần root:

1. **Base**: tải/verify SHA-256, giải nén bằng
   `tar --delay-directory-restore --numeric-owner -xpf`.
2. **Pacman**: `pacman.conf` đặt `DownloadUser = root`,
   `DisableSandboxFilesystem`, `DisableSandboxSyscalls`; mirror
   `https://de3.mirror.archlinuxarm.org/$arch/$repo`.
   Keyring: `pacman-key --init` (một lần) và `--populate archlinuxarm`; có thể
   chạy phần keyring bằng container Arch x86_64 vì gpg-agent dưới qemu/proot bị
   treo. Sau đó `pacman -Syu` và `pacman -S` dưới
   `proot -0 -q qemu-aarch64-static`.
3. **wvkbd**: cài build deps, clone/build, copy binary, bỏ build deps.
4. **Hardware layer**: giải nén `platform-apple-4k.tar.gz` + firmware tar vào
   rootfs. Không chạy `depmod` vì platform layer đã có `modules.dep`,
   `modules.alias`, `modules.builtin`.
5. **Overlay**: systemd units, NetworkManager, networkd, getty autologin,
   labwc/waybar/foot/tmux, lock/powerd, PIN hash, polkit rule, Wi-Fi profile.
6. **Ownership**: trong user namespace có mapping
   `0→1000, 1000→100999` (subuid/subgid), `chown -R 0:0` rồi
   `chown -R 1000:1000 /home/tablet`.
7. **ext4**: `mke2fs -t ext4 -U e0ce46c1-... -d rootfs root.ext4` với kích thước
   đúng p2 (30,924,603,392 bytes). `e2fsck -fn` phải clean.
8. **Disk image**: copy p1/GPT từ image v8, ghi root ext4 vào offset
   `262400 * 4096`; boot partition phải byte-identical.
9. **Audit**: SHA-256 root/image, GPT, PARTUUID, `e2fsck`, manifest package,
   `systemd-analyze verify`, `sshd -t`, `py_compile`.

## 6. Boot và test

- Boot bằng service bền (không chạy `orchard launch` trực tiếp trong shell):
  `orchard-disk-arch.service` phục vụ `ipad-work-arch-disk.img`, chờ DFU.
- Một lần DFU sạch; sau đó kiểm tra theo thứ tự:
  1. USB `05ac:1014`, serial `ttyACM0`, login `tablet`.
  2. `systemctl is-system-running`, `systemctl --failed`.
  3. `usb0` có `172.16.42.1/30`, host `enp101s0f3u1` lên, SSH được.
  4. `labwc` chạy trên tty1, waybar/foot/tmux, không có qs.
  5. Touch, OSK, PIN lock, rotation, brightness, audio, Wi-Fi/BT.
  6. Cold boot 3/3, recovery 2/2 (sau khi ổn định).
- Gate: nếu boot dừng, đọc serial + `systemctl --failed` trước khi đổi gì.

## 7. Rủi ro và fallback

| Rủi ro | Giảm thiểu |
|---|---|
| systemd không boot với kernel Orchard | Kernel 7.3 có systemd; initrd chỉ mount root rồi exec `/sbin/init`. Nếu fail, serial log sẽ chỉ rõ unit. |
| Wi-Fi/BT thiếu firmware/service | Platform layer có `orchard-a7-wifi-generator`, `a7-wifi-start`, udev rules; firmware tar có BCM43241/HCD. |
| GPU Mesa/powervr mismatch | Mặc định pixman; chỉ bật gles2/Zink sau khi desktop ổn. |
| labwc touch/rotation | Dùng `touch-output` + `rotate-output` đã kiểm chứng trên Alpine; nếu lỗi, map tay `apple-z2` → `DSI-1`. |
| OSK không có package | Build `wvkbd` từ source; fallback `squeekboard` có sẵn trong `extra`. |
| Rootfs quá lớn/RAM | Bỏ kernel/firmware generic, không cài browser nặng ở image đầu; zram 1.5 GiB. |
| Mất quyền truy cập | Giữ serial getty + USB network; SSH password/key; v9 Alpine và v8 làm fallback. |

Fallback đã có:

- `build/ipad-work/ipad-work-disk-v9.img` — Alpine + no-op fsck + localmount,
  `e2fsck -fn` clean (chuẩn bị cho option 1, chưa boot lại).
- `build/ipad-work/ipad-work-disk.img.before-localmount` — bản v8 trước patch.
- `dev-20261204-ipad-work8` release + rootfs/disk cũ.
- IPSW iPadOS 12.5.8 trên host.

## 8. Trạng thái hiện tại (22:00)

**Image Arch đầu tiên đã dựng xong, chưa boot hardware.**

- Base Arch đã giải nén, upgrade, bỏ generic kernel/firmware.
- 405 package trong rootfs; `labwc 0.20.3`, `waybar 0.16.0`, `foot 1.28.0`,
  `NetworkManager 1.58.1`, `systemd 262.2`, `mesa 26.3.1`,
  `vulkan-powervr 26.3.1`, `gtk4 4.24.2`, `gtk4-layer-shell 1.3.0`.
- `wvkbd 0.21` build từ source, cài `/usr/local/bin/wvkbd-mobintl`.
- Orchard platform layer + firmware đã extract: kernel modules/DTB/initrd,
  `orchard-a7-wifi`, UCM `Orchard/ipad-air`, firmware BCM43241/HCD/GPU/touch.
- User `tablet` UID/GID 1000, nhóm `wheel,audio,video,input,render,seat`;
  root locked; PIN `474601` (PBKDF2) trong `/etc/ipad-work/pin` owner tablet;
  Wi-Fi profile `Will`; SSH host keys + authorized key của host.
- systemd units đã enable: NetworkManager, sshd, bluetooth, seatd,
  iio-sensor-proxy, systemd-networkd (`usb0` 172.16.42.1/30 + DHCP server),
  systemd-timesyncd, getty tty1 autologin, serial ttyGS0, orchard-a7-wifi.
- Check offline: `sshd -t` rc=0; `systemd-analyze verify --man=no` rc=0;
  GI `Gtk4LayerShell` OK; `labwc --version`/`waybar --version` OK;
  `wvkbd-mobintl --help` OK.
- Root ext4: 30,924,603,392 bytes, UUID `e0ce46c1-...`, label `ipad-work`,
  78,740 file, 717,772/7,549,952 block; `e2fsck -fn` clean.
- Disk image: `build/arch-distro/out/ipad-work-arch-disk.img`, 32,000,000,000
  bytes (sparse, ~2.2 GiB allocated); p1 byte-identical với v8;
  root PARTUUID khớp boot entry.
- Manifest/audit:
  `build/arch-distro/out/releases/dev-20261204-ipad-work-arch1/`.

**Chưa làm:** boot Arch trên iPad, test touch/OSK/PIN/rotation/brightness/
audio/Wi-Fi/BT, cold boot 3/3, recovery 2/2.

**Bước tiếp theo:** tắt iPad hẳn, chạy `scripts/orchard-disk-arch.sh` để
stop launcher v8 và serve image Arch, rồi vào DFU. Script từ chối chạy khi
iPad còn ở mode Linux để không rút disk đang sống.

## 9. Tái lập

Pipeline hiện được chạy thủ công (không dùng `orchard build`); các bước chính:

1. `curl` + `sha256sum` base; `tar --delay-directory-restore -xpf`.
2. `pacman.conf`: `Architecture = aarch64`, `DownloadUser = root`,
   `DisableSandboxFilesystem`, `DisableSandboxSyscalls`, `SigLevel = Never`
   (build-only; xem F30). Mirror `https://de3.mirror.archlinuxarm.org/$arch/$repo`.
3. Keyring: `pacman-key --init` + `--populate archlinuxarm`; chạy phần keyring
   bằng container Arch x86_64 vì gpg-agent dưới qemu/proot treo.
4. `pacman -Syu`, rồi `pacman -S --noscriptlet` bộ package runtime; chạy bù
   `systemd-sysusers`, `ldconfig`, `ssh-keygen -A`.
5. Build `wvkbd 0.21` từ source bằng gcc trong rootfs; cài binary; bỏ build deps.
6. Extract platform layer + firmware; copy overlay + `ipad-work-*` scripts;
   tạo user/PIN/Wi-Fi/SSH key; enable systemd units.
7. Trong user namespace map `0→1000, 1..65535→100000..`:
   `chown -R 0:0`, `chown -R 1000:1000 /home/tablet`,
   `mke2fs -t ext4 -U e0ce46c1-... -d rootfs root.ext4`.
8. Copy p1/GPT từ `ipad-work-disk.img.before-localmount`, ghi root.ext4 vào
   offset `262400*4096`; `cmp` boot partition; `e2fsck -fn` bản extract mới.

Chưa có orchestrator `build.py`; manifest ghi input SHA-256 và output SHA-256
để audit. Việc tách script tái lập là bước tiếp theo sau khi hardware boot ổn.
