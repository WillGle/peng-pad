# New distro `ipad-work` — component checklist (giữ DFU boot)

Mục tiêu: thay userland Orchard/Omarchy bằng một distro nhẹ, vẫn dùng **đúng
chuỗi DFU → checkm8 → iBSS/iBEC → m1n1 → kernel/DTB** đã kiểm chứng. Không
viết lại BootROM/boot chain.

Nguồn số liệu: `logs/inventory-20261204-150758.log` (iPad Air 1, j71, 2026-12-04).

## 1. Chuỗi boot: giữ gì, thay gì

```text
Power+Home → DFU (05ac:1227)
  → gaster/checkm8
  → patched iBSS → patched iBEC
  → Apple DeviceTree + trust cache
  → m1n1
  → /boot/loader/entries/*.conf
  → kernel + initramfs + DTB
  → rootfs
```

| Lớp | Giữ từ Orchard? | Ghi chú |
|---|---|---|
| BootROM/DFU | **Giữ** | Phần cứng; checkm8 không vá được |
| gaster/checkm8 | **Giữ** | Host tool, chỉ chạy từ DFU |
| iBSS/iBEC/DeviceTree | **Giữ** | Từ IPSW 12.5.8 16H88 của j71 |
| trust cache | **Giữ** | Orchard payload |
| m1n1 | **Giữ** | Loader/payload cho A7 |
| `/boot` + boot entry | **Giữ format** | FAT32, entry `linux/initrd/devicetree/options` |
| Kernel + modules + DTB | **Giữ nếu Level 1** | `linux-orchard-apple-4k`, `s5l8960x-j71.dtb` |
| Firmware | **Giữ** | Wi-Fi/BT/GPU/touch (`/usr/lib/firmware` 1.9 MB) |
| GPU stack | **Giữ** | `powervr` + Mesa 27 + Zink/Vulkan |
| Init/userland | **Thay** | systemd/Omarchy → distro mới |
| Shell/compositor | **Thay** | qs/labwc → shell nhẹ (vẫn có thể dùng labwc) |
| Apps | **Thay** | bỏ Firefox/qs nặng; thêm foot/tmux/ssh/mosh |

**Tethered**: mỗi cold boot vẫn cần host + cáp USB + `orchard launch --ibss`
(hoặc payload tương đương). Giữ DFU = giữ tethered; không có bootloader vĩnh
viễn trên A7.

## 2. Ba mức thay thế

### Level 1 — thay userland/rootfs (khuyến nghị)

Giữ nguyên Orchard boot + kernel + DTB + modules + firmware + GPU.
Chỉ thay `/` (và `/home` nếu muốn), giữ `/boot` và entry.

**Cần xây:**
- rootfs base: Alpine 3.24 + OpenRC **hoặc** Arch ARM minimal + systemd.
- init/services: seatd, dbus, NetworkManager, BlueZ, PipeWire/WirePlumber,
  greetd/autologin (hoặc login trực tiếp).
- compositor: labwc (dùng bản Orchard patched) hoặc sway/weston/cage.
- shell/launcher: layer-shell nhẹ (Rust/Smithay, Qt Quick tối ưu, hoặc GTK);
  có thể bắt đầu bằng labwc + foot/tmux, không shell.
- hardware daemons: port `arch-ipad-touch-output`, `arch-ipad-scale-output`,
  `arch-ipad-rotate-output`, `arch-ipad-auto-brightness`, `omarchy-powerd`,
  `omarchy-keyboard`, `omarchy-mute-switch`.
- lock/OSK: swaylock + wvkbd/squeekboard, hoặc lock PIN riêng; giữ
  `/etc/orchard/pin` + `/etc/pam.d/omarchy-lock-password` nếu muốn PIN cũ.
- apps: foot, tmux, ssh, mosh, WebKit (epiphany/surf), zathura/mupdf,
  foliate/folio, waypipe/FreeRDP.
- build/install: image builder, `orchard install`/partition writer, rollback.

**Không cần:** viết lại m1n1/U-Boot/iBoot, driver GPU, firmware.

### Level 2 — thay cả kernel (rủi ro cao)

Giữ DFU + m1n1, nhưng tự build kernel/DTB/modules. Cần:
- kernel config/patches cho A7 (display, GPU powervr, apple-z2, Wi-Fi/BT,
  audio CS42L81, charger tristar, PMIC, USB, cpufreq/thermal).
- DTB `s5l8960x-j71` và các fixup của m1n1.
- firmware + Mesa powervr/Zink tương thích.
- boot entry mới + initramfs.
Chỉ làm nếu Level 1 chứng minh kernel hiện tại là nút thắt.

### Level 3 — thay boot chain (không khuyến nghị)

Tự viết/duy trì m1n1/U-Boot/iBoot patches. Giữ DFU vẫn được nhưng không có lợi
ích so với Orchard, rủi ro cao, không tăng tốc.

## 3. Component map từ inventory

| Chức năng | Hiện tại (Orchard) | New distro |
|---|---|---|
| Kernel | `linux-orchard-apple-4k 0.3.22-1`, 7.3.0-rc1 | giữ (L1) |
| DTB | `s5l8960x-j71.dtb` | giữ |
| Boot entry | `/boot/loader/entries/omarchy-a-*.conf` | đổi `root=PARTUUID`, giữ format |
| Storage | `asp0n1p1` FAT32 1 GB `/boot`; `asp0n1p2` ext4 10.2 GB `/` | giữ `/boot`; root mới cùng partition hoặc partition riêng |
| GPU | `powervr`, firmware `powervr/rogue_*.fw`, Mesa 27, Zink | giữ; env `PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1`, `MESA_LOADER_DRIVER_OVERRIDE=zink` |
| Display | 1536×2048@60, scale 2, transform 270 | giữ config |
| Touch | `apple_z2`, `/dev/input/event2`, firmware `apple/dfrmtfw-*.bin` | giữ module + udev/group input |
| Wi-Fi | `brcmfmac` + `apple_a7_wlan`, `orchard-a7-wifi.service` | giữ firmware; NetworkManager/wpa_supplicant |
| USB net | `orchard-usb-network.service`, `usb0` 172.16.42.1/30 | giữ hoặc config NCM tương đương |
| SSH | `orchard-ssh.service` (dropbear) | giữ/sshd |
| Bluetooth | `hci_uart` + `btbcm`, BlueZ | giữ firmware; BlueZ |
| Audio | `snd_soc_cs42l81`, `snd_soc_apple_s8000_mca`, UCM, PipeWire | giữ UCM; PipeWire/WirePlumber |
| Power | `apple-tristar-charger`, PMIC, `omarchy-powerd` | port powerd hoặc daemon riêng |
| Backlight | `20a110000.i2c:pmic@3c:backlight@600` | port brightness script |
| Rotation | `iio-sensor-proxy`, `arch-ipad-rotate-output` | port hoặc iio-sensor-proxy + script |
| Mute switch | `omarchy-mute-switch` | port |
| OSK | wvkbd `wvkbd-mobintl-*`, `omarchy-keyboard` | giữ wvkbd; viết policy show/hide |
| Lock | qs LockView + PAM PIN | swaylock/custom; giữ PAM PIN nếu muốn |
| Remote | SSH/tmux/mosh; Wi-Fi 4.5 ms, USB 2 ms | giữ; thêm waypipe/FreeRDP |

## 4. Baseline hiện tại (dùng làm mốc)

- CPU: 2× Cyclone 1.4 GHz; RAM 932 MB; zram 1.8 GB (đã dùng 233–326 MB swap).
- Kernel boot: **1 min 8.9 s**; userspace: **7.8 s**; graphical target 7.8 s.
- qs startup: ~60–90 s; idle 5 s ~1%; RSS ~259–266 MB.
- qs tương tác: swap p50 15–41 ms, **p90 76–115 ms**, max 215 ms; render QML
  ~0 ms; CPU idle 80.6% → nút thắt là swap/scanout, không phải CPU/QML.
- qs toggle control center: ~5 fps (interval p50 188–195 ms, p90 810–904 ms);
  swap p90 44–101 ms.
- qs software: RSS 242 MB; renderer total p90 29.7 ms; chưa có frame interval.
- **Minimal shell** (labwc + foot, không qs): labwc 9% CPU/5 s, foot 5%,
  RAM **515 MB used / 417 MB available**, terminal **~16.5 cập nhật/s**.
- Boot tổng đến desktop dùng được: ~2–3 phút (qs); minimal shell nhanh hơn.
- GPU: `GPU-PROBE PASS`, `PowerVR Apple A7`, Zink/Vulkan.
- Display: simpledrm, 1 CRTC/1 plane, chỉ XR24; không import dma-buf → không
  direct scanout. Đây là giới hạn thứ hai sau qs.
- Raw framebuffer: 12.58 MB / 6.11 ms ≈ **2.06 GB/s**; output latency đo được
  **53 ms** tại thời điểm chụp → đường panel/memory đủ nhanh.
- strace labwc: ioctl chậm nhất 13.9 ms; hàng nghìn `SYNCOBJ_*`, `PRIME_*`,
  `DMA_BUF_IOCTL_EXPORT_SYNC_FILE`, `PVR_VM_MAP` mỗi animation → overhead
  Zink/GBM/PowerVR. Terminal ~16.5 Hz vẫn bị user đánh giá e-ink.
- **DRM page flip trên VT2: 164–175 Hz** (`modetest -v`), panel mode 60 Hz.
- **VT2 labwc pixman/gles2 + client 60 Hz: đều ~60 fps** (timestamp 16–17 ms).
  Test terminal 16.5 Hz trước đó bị client `sleep 0.05` giới hạn. Kết luận:
  display/DRM/labwc đủ 60 Hz; **qs/Quickshell mới là nút thắt**. Xem
  `docs/COMPOSITOR-PATH.md`.
- Touch: 618 events/300 s + 183 events/90 s, không reset `apple-z2`.
- Pin: 62–67%, có lúc `Charging +0.9…1.0 A`, temp 38–40°C.
- Remote: Wi-Fi 4.5 ms, USB 2.0 ms (ping).

**Mục tiêu cho `ipad-work`:**
- idle RAM < 400 MB (không shell) / < 500 MB (có shell nhẹ).
- userspace boot < 5 s; shell hiện < 2 s.
- frame interval p50 16–17 ms, p90 ≤ 20 ms; render ≤ 8 ms.
- idle CPU < 3%; idle current < 0.3 A (khi màn hình sáng).
- giữ đủ touch, rotation, brightness, audio, Wi-Fi/BT, charger, OSK, PIN lock.

## 5. Thứ tự làm

1. **Đã chốt Level 1**: giữ Orchard boot/kernel/DTB/firmware/GPU + **giữ
   labwc**; **bỏ qs/Quickshell**; dùng shell nhẹ (foot/tmux + layer-shell).
   Chọn base Alpine/OpenRC hay Arch/systemd.
2. Prototype an toàn trên **VT2**: labwc gles2 hoặc pixman + shell nhẹ; đo
   frame/RAM/latency; không live-swap compositor VT1 (F24).
3. Prototype minimal session (touch/gesture/OSK/lock/brightness/rotation);
   đo lại frame/RAM/boot/idle 15 phút.
4. **Đã test QEMU userspace 18:19**: Alpine rootfs 599 MB boot initramfs,
   OpenRC + udev + dbus + seatd + labwc pixman + waybar + foot/tmux + wvkbd +
   mako chạy; ảnh `docs/screenshots/qemu-rootfs-*.png`, chi tiết
   `docs/QEMU-ROOTFS.md`. Còn disk boot + hardware scripts.
5. **Đã build Orchard release `dev-20261204-ipad-work6`** (apple-4k): audit
   PASS, firmware Wi-Fi/BT/touch/GPU + PipeWire/`pipewire-alsa` đã có, session/
   runlevels đủ. Disk install chặn ở quyền USB host; chưa ghi iPad. Chi tiết
   `docs/ORCHARD-RELEASE.md`, hardware `docs/HARDWARE-SCRIPTS.md`.
6. Chỉ khi đạt target mới ghi lên iPad qua `orchard install`; giữ `/boot` +
   entry rollback.
7. Cold boot 3/3 + recovery 2/2 trước khi coi là sản phẩm.

## 6. Câu hỏi cần chốt

- **Đã chốt**: Level 1; bỏ qs; giữ Orchard kernel/DTB/firmware/GPU.
- Base: Alpine + OpenRC (nhẹ) hay Arch + systemd (tương thích package)?
- Shell: foot/tmux trước, rồi layer-shell nhẹ (Rust/Smithay/Qt Quick tối ưu)?
- Lock: giữ PIN PAM hay dùng password/SSH key?
- Có cần Firefox/WebKit local hay chỉ remote (waypipe/FreeRDP)?
- Rollback: giữ root Orchard trên partition riêng hay chỉ giữ image trên host?
- Compositor: giữ labwc gles2 (ít CPU, nhiều RAM) hay pixman (nhiều CPU, ít
  RAM)? Cả hai đạt 60 fps với client đơn giản; chọn theo pin/RAM.
- Display driver thật (Level 2) chỉ cần nếu muốn direct scanout/tiết kiệm hơn;
  không cần cho 60 Hz cơ bản.
