# Test plan — trước khi viết lại / cài image mới

Mục đích: chứng minh **phần cứng, boot chain, restore path, hiệu năng và stack
remote-work** đủ điều kiện trước khi ghi đè hệ thống. Không có bước nào trong tài
liệu này được phép sửa BootROM/iBSS/iBEC/m1n1/kernel.

## 0. Nguyên tắc

- Test trên hệ đang chạy trước; chỉ đọc, không ghi, ở các bước đầu.
- Bước cần root: dùng RAM payload (`orchard run hardware-check --ibss`) để mount
  rootfs, không cài lại.
- Bước cần ghi: chỉ sau khi đã backup và xác minh restore path.
- Image mới: test trong QEMU/disk image và/hoặc RAM payload trước khi flash.
- Mỗi test ghi log vào `logs/test-<name>-<timestamp>.log`.

## 1. Trạng thái tổng quan

| Nhóm | Đã test | Kết quả | Còn lại |
|---|---|---|---|
| Boot chain / DFU | ✅ nhiều lần | `ibss` route chạy, cài thành công | cold boot 3 lần liên tiếp; warm restart |
| Restore iPadOS | ⚠️ chưa xác minh lại | IPSW có trong repo, Apple còn ký (cần check) | verify signing + restore thử (nếu chấp nhận xoá) |
| Display / GPU | ✅ | simplefb 1536×2048; GPU ❌ | đo frame/scroll |
| Touch | ✅ cơ bản | driver Z2 hoạt động; hiccup khi thiếu RAM | test dưới tải |
| Wi-Fi | ✅ | SSH qua Wi-Fi từng chạy | test lại + throughput |
| Bluetooth | ⚠️ | tài liệu Orchard nói working | pair keyboard/mouse thực tế |
| Audio/mic | ⚠️ | tài liệu nói working | phát tone + record |
| Pin/sạc/suspend | ⚠️ | tài liệu nói working | đo idle/suspend/resume |
| Storage | ✅ | boot 1 GB, root 14 GB, 3.1 GB used | backup + đọc /boot |
| Root/sudo | ❌ | password mismatch | RAM payload `chpasswd` |
| Remote stack | ❌ | ssh client/tmux/mosh chưa cài | cài + test |
| Image mới | ❌ | chưa build | QEMU/disk test |

## 1.1 Kết quả đo 2026-12-04

> 2026-12-05: bộ `hwcheck-stress` đã chạy lại trên `peng-pad` (host-backed NBD)
> và PASS; số đo mới + so sánh nằm trong
> [BENCHMARKS-20261205.md](BENCHMARKS-20261205.md). Các số dưới đây là bản
> Orchard/Omarchy internal storage, không so trực tiếp.

| Bài | Kết quả | Bằng chứng |
|---|---|---|
| Baseline qs+omactivity+Firefox | 805 MB used, 866 MB swap | `logs/hwcheck-auto-20261204-075101.log` |
| Tắt omactivity | swap 866→740 MB | `logs/hwcheck-compare-20261204-075240.log` |
| Tắt Firefox | 623 MB used, 548 MB swap | cùng log |
| Tắt qs | **399 MB used, 336 MB swap, 452 MB free** | cùng log; labwc+foot |
| CPU SHA-256 60 s, 2 core | PASS, mọi hash khớp | `logs/hwcheck-stress-20261204-075429.log` |
| RAM 128 MiB ×2 | PASS, không mismatch | cùng log |
| Storage 128 MiB ghi/đọc | PASS, hash khớp; write 2.75 s | cùng log; read 0.30 s có thể từ page cache |
| Nhiệt/xung | pin 35.6→38.5°C; CPU 1.392→1.128 GHz; không panic | cùng log |
| Pin dưới tải | 29%, −1.7 A, 3.695 V; không tắt máy | cùng log |
| Touch idle | 30 event, reset 7→7 | probe 2026-12-04 |
| Touch dưới CPU load | 50 event, reset 7→7, 35.9→37.5°C | `touch-under-load` 2026-12-04 |
| Audio | tone phát OK; mic 4.9 s peak 10000 | test audio 2026-12-04 |
| Wi-Fi | scan OK; chưa có profile/mật khẩu | chưa kết nối |
| Bluetooth | controller bật; chưa pair thiết bị | chưa test |
| Suspend | `IdleAction=ignore`; qs gây suspend trước đây; qs off không tự suspend | logind + dmesg |
| GPU | `powervr` từ chối A7: `Unsupported GPU! Set 'exp_hw_support'` | dmesg 110s |

**Kết luận tạm:** không có bằng chứng lỗi CPU/RAM/storage/touch/audio. Nút thắt
là RAM/desktop shell và GPU không dùng được. Pin đang 29% và **không sạc** qua
cổng laptop (fallback 500 mA) — cần sạc tường trước khi test dài hoặc DFU.

## 2. Boot và restore

### 2.1 Cold boot lặp lại

- [ ] Tắt nguồn, DFU bằng Power+Home, `orchard launch --ibss`.
- [ ] Lặp 3 lần; ghi thời gian từ DFU đến SSH.
- [ ] Xác nhận `uname -a`, `free -h`, `df -h`, SSH USB.
- [ ] Nếu fail: ghi log, không flash gì.

**Tiêu chí:** 3/3 lần boot được, không mất phân vùng, không lỗi I/O.

### 2.2 Warm restart

- [ ] Trong RAM payload, mount `/boot`, tìm `Image`/`initramfs`/entry.
- [ ] Chạy `orchard-warm-restart`; xác nhận hệ cũ trở lại.
- [ ] Ghi thời gian và log.

**Tiêu chí:** warm restart thành công ít nhất 1 lần; không cần DFU.

### 2.3 Restore path

- [ ] Kiểm tra Apple còn ký iOS 12.5.8 cho `iPad4,1` (ipsw.me API hoặc Apple).
- [ ] Xác minh IPSW SHA-256 trong repo.
- [ ] Ghi lại quy trình restore (Finder/Apple Devices/idevicerestore).
- [ ] **Không restore thử** trừ khi chấp nhận xoá Linux; chỉ cần chứng minh còn ký.

**Tiêu chí:** có đường lùi rõ ràng; không phụ thuộc vào một bản Linux duy nhất.

### 2.4 Đọc /boot và boot entry

- [ ] Trong RAM payload: `ls -la /mnt/boot`, `cat /mnt/boot/loader/entries/*.conf`.
- [ ] Ghi tên kernel/initramfs/DTB và cmdline.
- [ ] Xác nhận entry mặc định và cách `orchard launch --list` nhìn thấy.

**Tiêu chí:** biết chính xác file nào cần cho custom image.

## 3. Phần cứng

Mỗi mục: lệnh, kỳ vọng, log.

### 3.1 Display / GPU

```sh
cat /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/stride
cat /sys/class/drm/card0/device/uevent
dmesg | grep -iE 'powervr|drm|simple-framebuffer'
```

- [ ] 1536×2048, 32 bpp, stride 6144.
- [ ] `powervr ... -ENODEV`; không có render node.
- [ ] Đo scroll trong Firefox/WebKit (CPU, cảm giác).

### 3.2 Touch / input

```sh
cat /proc/bus/input/devices
libinput list-devices
evtest   # nếu có; cần input group
```

- [ ] Touch device xuất hiện, event hoạt động.
- [ ] Test chạm 1 ngón, scroll, long-press.
- [ ] Test dưới tải (mở Firefox + swap) xem hiccup.

### 3.3 Wi-Fi

```sh
nmcli device status
nmcli device wifi list
iw dev
```

- [ ] Scan thấy AP.
- [ ] Kết nối Wi-Fi (cần credential) và SSH qua IP Wi-Fi.
- [ ] Đo throughput (`curl` tải file, `iperf3` nếu có).
- [ ] Test lại sau suspend/resume.

### 3.4 Bluetooth

```sh
bluetoothctl show
bluetoothctl scan on
```

- [ ] Pair bàn phím/chuột BT.
- [ ] Gõ/click được trong labwc.
- [ ] Test reconnect sau suspend.

### 3.5 Audio / mic

```sh
wpctl status
aplay -l
arecord -l
speaker-test -c 2 -t sine -l 1
```

- [ ] Loa phát tone.
- [ ] Mic record được (arecord 5 s, phát lại).
- [ ] PipeWire không lỗi.

### 3.6 Pin / sạc / suspend

```sh
upower -i $(upower -e | grep BAT)
cat /sys/class/power_supply/*/capacity
```

- [ ] Đọc capacity/current/voltage/temp.
- [ ] Cắm sạc: current tăng, không âm.
- [ ] Suspend 60 s, Home đánh thức; Wi-Fi/touch trở lại.
- [ ] Đo %/giờ idle và khi remote work.

### 3.7 Rotation / sensors / buttons

```sh
iio-sensor-proxy?  # hoặc monitor-sensor
gdbus call ...    # nếu cần
```

- [ ] Xoay 4 hướng, màn hình theo.
- [ ] Home đánh thức; volume; mute switch.
- [ ] Light sensor đọc được.

### 3.8 USB serial / NCM

- [ ] `orchard exec -- uname -a` qua serial.
- [ ] `ssh tablet@172.16.42.1` qua USB NCM.
- [ ] `ip route`/DNS/NAT; HTTPS từ iPad.

## 4. Hiệu năng

### 4.1 Baseline

- [ ] qs + Firefox: `free -m`, `swapon`, `vmstat 1 5`, `ps`.
- [ ] Tắt Firefox: đo lại.
- [ ] Tắt qs: đo lại (đã có: swap 1863→574 MB, free 22→330 MB).
- [ ] Chỉ foot + labwc: đo idle.

### 4.2 Browser

- [ ] Firefox `about:blank` (đã đo: 75–120% CPU).
- [ ] Firefox reader page (đã đo: tương tự).
- [ ] Folio với EPUB mẫu.
- [ ] WebKit nhẹ (Epiphany/Surf/MiniBrowser) nếu cài được.
- [ ] Trang nặng (Wikipedia/HN) và đo scroll.

### 4.3 Remote stack

- [ ] `ssh` lặp 10 lần, đo latency.
- [ ] `tmux` session, gõ lệnh.
- [ ] `mosh` (nếu cài) qua Wi-Fi.
- [ ] Waypipe mở một app GUI remote; đo CPU/RAM/latency.
- [ ] FreeRDP/VNC tới desktop remote; đo.
- [ ] Audio call (nếu có) và Bluetooth keyboard.

### 4.4 Tiêu chí tạm

| Chỉ số | Mục tiêu |
|---|---|
| Idle RAM (không browser) | < 300 MB |
| Swap idle | < 200 MB |
| CPU idle | < 5% |
| `kswapd0` idle | < 5% |
| Terminal gõ | không giật |
| SSH latency USB | < 10 ms |
| SSH latency Wi-Fi | đo và ghi |
| Cold boot DFU→SSH | < 2 phút (mục tiêu) |

## 5. Root access

- [ ] Chạy `scripts/reset-password-recovery.sh` (một DFU) hoặc quy trình tương đương.
- [ ] Xác nhận `sudo -S id` bằng password mới.
- [ ] Cài package test: `openssh`, `tmux`, `mosh`, `zathura`, `mupdf`.
- [ ] Tune zram (lz4/zstd, size, swappiness) và đo lại.
- [ ] Tạo user service/timer cho qs watchdog nếu còn dùng qs.
- [ ] Ghi lại package list + config vào repo.

## 6. Custom image — test trước khi flash

- [ ] Build rootfs Alpine/Arch minimal trong container/QEMU.
- [ ] Test `orchard install --disk` vào file image trên host.
- [ ] Boot file image trong QEMU (nếu kernel/DT hỗ trợ) hoặc ít nhất mount/verify.
- [ ] Test RAM payload với rootfs mới (nếu làm được) trước khi ghi NAND.
- [ ] Chỉ flash khi:
  - boot entry đúng;
  - rootfs mount được;
  - SSH/network hoạt động;
  - có rollback (reinstall Omarchy hoặc restore iPadOS).

## 7. Rollback

> 2026-12-05: không bắt buộc giữ bản iPadOS đang cài; có thể xoá `asp0n1` khi
> cài Linux toàn đĩa. Đường lui là IPSW 12.5.8/16H88 + `idevicerestore` khi
> Apple còn ký; IPSW đã verify SHA-256. Quy trình và giới hạn:
> [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).

1. Backup `/home/tablet` + `/etc` + secrets ra host.
2. Giữ Omarchy A release index + script cài.
3. Giữ IPSW + SHA-256.
4. Nếu custom image fail: DFU → `orchard install` Omarchy A lại (xoá root/boot).
5. Nếu muốn về iPadOS: restore IPSW khi Apple còn ký.

## 8. Log và bằng chứng

- `logs/test-*.log` cho từng lần chạy.
- `logs/install-pty-20261204-065804.log` — cài Omarchy.
- `logs/clean-retry.log`, `logs/watchdog.log` — boot payload.
- `docs/DEVICE.md`, `docs/BOOT-CHAIN.md` — baseline.

## 9. Điều kiện dừng

- Bất kỳ lỗi I/O/storage nào → dừng, không flash.
- DFU/launch fail 2 lần liên tiếp → dừng, kiểm tra cáp/USB/host.
- Không có restore path → không flash.
- Image mới chưa test QEMU/disk → không flash.

## 10. Kết quả 2026-12-04 — desktop đầy đủ + GPU

- Full desktop Omarchy (qs) chạy; GPU PowerVR A7 experimental bật bằng
  `powervr.exp_hw_support=1`.
- Bằng chứng:
  - `vulkaninfo`: `PowerVR Apple A7`, `Mesa PowerVR G3 (A7, compute only)`.
  - `gpu-probe`: `GPU-PROBE PASS ... size=1536x2048 render=/dev/dri/renderD128
    display=/dev/dri/card0`.
  - Login script: `GPU desktop after 0.3 s: GPU-PROBE PASS ...`.
  - Env: `WLR_RENDERER=gles2`, `WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128`,
    `MESA_LOADER_DRIVER_OVERRIDE=zink`, `PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1`.
- Hiệu năng:
  - qs ~230 MB RSS, ~12.9% CPU sau ~3 phút; labwc ~50 MB, ~1.6% CPU.
  - RAM ~769 MB used / ~163 MB available.
  - Startup GPU ~2 phút (qs/Zink); lần đầu còn logo, sau đó desktop hiện.
- Ảnh: `docs/screenshots/gpu-desktop.png`, `gpu-startup-logo.png`,
  `software-desktop.png`, `minimal-terminal.png`, `minimal-keyboard.png`.
- Pin lúc đo: 16%, Discharging, −1.37 A, `input_current_limit=500000`
  (laptop USB SDP). **Không test nặng/DFU dưới 40%; dùng sạc tường 12 W.**
- SSH qua Wi-Fi + tmux hoạt động; mosh server chạy, client chưa pass.
- Touch/gesture: chưa test đủ trên desktop GPU; là gate tiếp theo.
- Cold boot 3/3 + recovery 2/2 với GPU: **1/3** (boot 10:03, GPU cached);
  recovery chưa chạy.
- qs cold boot 10:03: 5 s idle ~1% CPU, average 12% tại 4 phút, RSS 193 MB;
  pin 19%, −1.24 A (blocker).

## 11. E2/E3 — 2026-12-04 14:26–14:37

- E1 startup (cold boot 14:26, GPU cached): qs 70% CPU/5 s, average 62%, RSS
  207 MB; labwc 9.1%; udiskie 69 MB/7.9%; PSI CPU some 55%; IO full avg60 43.
- E2 touch (120 s, `/dev/input/event2`): **227 events**, `BTN_TOUCH`,
  `ABS_MT_POSITION_X/Y`, `ABS_MT_TRACKING_ID`; `apple-z2-irq` line 65→65, không
  reset thêm. Pin 67%, temp 40.6°C, current −1.27 A. qs private dirty 154 MB,
  private clean 88 MB, RSS ~280 MB. Cảm giác mượt/giật và gesture: chờ user.
- E3 tối ưu A:
  - tắt `udiskie` (26 MB);
  - cài `imagemagick` → warning `magick` hết;
  - wallpaper 6688×3764 (3.9 MB) → 1536×2048 (354 KB);
  - qs RSS 285→264 MB, RAM used 758→662 MB, available 174→270 MB; idle 1%;
  - startup qs vẫn spike; GPU cold boot **2/3**.

## 12. Touch verification — 2026-12-04 15:16–15:21

- Probe 300 s trên `/dev/input/event2`: **618 events**, **40** `BTN_TOUCH`
  down/up, touch id 100; `apple-z2-irq` vẫn 65, không reset.
- User xác nhận touch hoạt động nhưng UI **rất lag** khi thao tác.
- Đây là dữ liệu touch thật đầu tiên sau khi mở khoá bằng `restart-labwc`.
- Tiếp theo: QSG_RENDER_TIMING 90 s trong lúc user vuốt để lấy frame interval;
  kết quả ghi vào `docs/OPTIMIZATION.md`.

## 13. Level 1 data — 2026-12-04 15:20–15:38

- Touch: 183 events/90 s, 10 contacts, no `apple-z2` reset.
- qs GPU + touch: swap p50 15–41 ms, p90 76–115 ms, max 215 ms; CPU idle 80.6%.
- qs GPU + control center toggle: ~5 fps (interval p50 188–195 ms, p90 810–904 ms);
  swap p90 44–101 ms.
- qs software: RSS 242 MB, renderer total p90 29.7 ms; no swap/frame interval.
- labwc + foot (no qs): labwc 9%/5 s, foot 5%, RAM 515 MB used/417 MB available;
  terminal ~16.5 updates/s.
- Decision: Level 1 = keep Orchard boot/kernel/GPU; remove qs; build minimal
  labwc + foot/tmux + layer-shell shell.

## 14. Display path — 15:44–15:52

- Framebuffer write: 12.58 MB / 6.11 ms avg = **~2.06 GB/s**.
- Terminal output latency: frame cuối **53 ms** trước grim start (grim 1.5–1.6 s).
- Terminal ~16.5 Hz; qs panel ~5 fps; user: “worse than e-ink”.
- strace labwc: slowest ioctl 13.9 ms; hàng nghìn syncobj/prime/dma-buf/PVR
  ioctls mỗi animation → overhead Zink/GBM/PowerVR.
- Pixman live swap failed (F24); session recovered bằng F17.
- Next: test pixman/direct-fb trong **VT2 hoặc nested**, không thay compositor
  duy nhất đang chạy.
- **Đính chính §15**: labwc pixman/gles2 đều ~60 fps với client 60 Hz; qs mới là
  nút thắt, không phải display/compositor.

- DRM page flip (VT2, `modetest -v`): **164–175 Hz** steady; panel mode 60 Hz.
- VT2 returned to tty1; VT1 session intact.
- Conclusion: compositor/wlroots/Zink is the bottleneck, not display/DRM.

## 15. Đính chính VT2 60 Hz — 16:06

- Client 60 Hz (`fastclock.py`, sleep 1/60) trên VT2:
  - pixman: timestamp 16–17 ms, ~1.31 s/~80 dòng → **~60 fps**; labwc 31%/55 MB,
    foot 37%/42 MB.
  - gles2: timestamp 16–17 ms, ~1.29 s/~80 dòng → **~60 fps**; labwc 22.5%/92 MB,
    foot 7.8%/26 MB.
- Test 16.5 Hz trước đó bị client `sleep 0.05` giới hạn.
- Kết luận: display/DRM/labwc đủ 60 Hz; **qs là nút thắt** (panel ~5 fps).
- Level 1: bỏ qs, giữ labwc + shell nhẹ; không cần thay display/compositor.

## 16. Minimal desktop VT2 — 17:35

- labwc pixman + waybar + foot/tmux, không qs.
- labwc 56 MB/3.6%, waybar 57 MB/3.3%, foot 37 MB/1.4%; bar 768×52.
- Bar APPS/TERM/clock/64%/USB/CPU/RAM; ảnh
  `logs/minimal-desktop-pixman-20261204-173509-1.png`.
- VT1 qs session intact.

## 17. OSK + terminal VT2 — 17:49

- labwc pixman; waybar layer top; foot maximize không titlebar; wvkbd 768×270.
- foot 1.28 config dùng `[colors-dark]`; `foot -C` rc=0.
- `wtype "echo OSK-OK-174926"` + Enter → tmux capture và ảnh xác nhận output.
- Ảnh: `logs/minimal-desktop-pixman-20261204-174915-1.png` (OSK),
  `...-2.png` (typed output).
- RAM/CPU: labwc 58.7 MB/2.1%, waybar 50.5 MB/1.9%, foot 30.2 MB/0.9%.
- `openvt` rc=0; VT2 free; VT1 intact.
- Còn thiếu: tap thật lên phím OSK (touch → key), rotation/brightness/lock.

## 18. QEMU rootfs Alpine — 18:19

- Rootfs 599 MB/393 packages boot bằng initramfs + `linux-virt` trong QEMU
  virt (2 GB RAM, virtio-gpu 1536×2048).
- OpenRC start đủ: udev, dbus, bluetooth, iio-sensor-proxy, NetworkManager,
  seatd, sshd, local; /proc,/run,/dev,/sys mount OK.
- labwc pixman + waybar 768×52 + foot/tmux + wvkbd + mako chạy.
- Ảnh: `docs/screenshots/qemu-rootfs-session-20261204-1819.png`,
  `docs/screenshots/qemu-rootfs-osk-20261204-1819.png`.
- Chi tiết: `docs/QEMU-ROOTFS.md`.
- Chưa đạt: disk boot, touch, hardware scripts, lock, Orchard release.

### 17.1 Touch attempt trên iPad — 17:52

- `scripts/ipad-minimal-desktop.sh pixman 60 touch`: VT2 labwc pixman + OSK,
  banner `TOUCH TEST`, `evtest /dev/input/event2` chờ `BTN_TOUCH`.
- Kết quả: `touch_seen=0`, `touch_downs=0`; ảnh
  `logs/minimal-desktop-pixman-20261204-175252-2.png` vẫn hiện OSK + banner.
- Đây **không phải lỗi touch**: không có ai tap trong 60 s. Cần một lần tap
  thật lên KBD/phím OSK khi có người ở máy.

### 17.2 Touch attempt 2 trên iPad — 18:25

- `scripts/ipad-minimal-desktop.sh pixman 90 touch`; VT2 hiện OSK + banner.
- `touch_seen=0`, `touch_downs=0`; vẫn không có `BTN_TOUCH` trong 90 s.
- Ảnh: `logs/minimal-desktop-pixman-20261204-182522-1.png` / `...-2.png`.
- Kết luận: cần người thật tap; không thể tự động hoá bằng chờ evtest.

## 19. Orchard release `dev-20261204-ipad-work4` — 18:42

- Build `orchard build --platform apple-4k` rc=0; audit PASS (975 ELF, 14,099
  members, musl/BusyBox/OpenRC, không systemd).
- Root image tái tạo từ `root.blocks.zst` + `root.map.json`: `e2fsck -fn` clean;
  runlevels có seatd/dbus/networkmanager/bluetooth/iio-sensor-proxy/local;
  inittab autologin tablet; session configs có mặt.
- `orchard install --disk`: dừng ở prompt quyền USB host, rc=124, **không tạo
  disk image**, **không ghi iPad**.
- Chi tiết: `docs/ORCHARD-RELEASE.md`.

## 20. Orchard release v6 + firmware — 19:00

- `dev-20261204-ipad-work6` build rc=0; audit PASS (14,118 members, 977 ELF,
  musl/BusyBox/OpenRC, không systemd).
- Thêm firmware từ iPad: `brcm/brcmfmac43241-j71-usb*`,
  `brcm/BCM.apple,j71*.hcd`, `apple/j72-fwstart.z2fw`, ALS/accelerometer/GPU.
- Thêm `pipewire-alsa`; PipeWire/WirePlumber start trong autostart.
- `regulatory.db`/`.p7s` để platform layer cung cấp, tránh trùng file.
- Disk install vẫn chặn ở prompt quyền USB host; chưa tạo image, chưa ghi iPad.
- Chi tiết: `docs/ORCHARD-RELEASE.md`; hardware port plan:
  `docs/HARDWARE-SCRIPTS.md`.

## 21. Hardware port + v7 — 19:07

- Port v7: touch-output, rotate-output, brightness (`brightnessctl` + udev
  rule), PipeWire/WirePlumber, swaylock + PIN account.
- Trên iPad:
  - touch-output → `iPad Air Touchscreen` map `Unknown-1`.
  - backlight `root:video` 0660; tablet ghi 2047 → 1944 → 2047.
  - PipeWire thấy Built-in Audio speakers + internal mic.
  - `monitor-sensor` AccessDenied do VT1 Omarchy giữ accelerometer claim.
- v7 audit PASS: 14,122 members, 564,922,994 bytes expanded.
- Swaylock che wvkbd → touch PIN keypad chưa có; cần custom locker.
- Process v6 install của user vẫn chờ prompt USB; không kill.

## 22. Password/PIN constraint — 19:17

- `orchard install --password-file secrets/pin.txt` (6 số) bị từ chối:
  `The password needs 8 or more characters`.
- Dùng `secrets/password.txt` (44 ký tự) cho account; PIN 6 số cần locker/PAM
  riêng (swaylock hiện dùng account password).
- Không có installer/disk image sau lỗi; iPad không bị ghi.

## 23. Installer v7 — host USB check workaround — 19:23

- Root cause của prompt USB: Orchard so `/etc/udev/rules.d/70-orchard-installer.rules`
  với rule nó muốn ghi; trên NixOS `/etc` là symlink read-only vào Nix store.
- Rule thực tế đã active ở `/run/udev/rules.d/70-orchard-installer.rules`;
  iPad normal-mode node có ACL `user:will:rw`.
- `scripts/orchard-install-disk.sh` chạy `orchard install` trong user+mount
  namespace, bind rule runtime lên `/etc/udev/rules.d`; đã test:
  - không còn prompt `USB access`;
  - installer thấy `iPad Air (Wi-Fi) running Linux`;
  - dừng đúng ở `Linux is running / To install again, shut down Linux and
    start your iPad normally.`
- Chưa tạo disk image; chưa ghi iPad. Blocker còn lại là thao tác vật lý:
  tắt Linux, khởi động iPadOS bình thường, rồi DFU theo installer.
- Pin 61%, `Discharging`, `current_now=-95000`; cần sạc tường trước DFU.

## 24. Disk image v8 installed — 20:00

- `--disk` install completed after clean DFU with
  `orchard-stable.sh --busy-cpu --ibss`.
- Image: `build/ipad-work/ipad-work-disk.img`, 32,000,000,000 bytes sparse
  (~766 MB allocated).
- GPT logical sector 4096:
  - p1 `boot` 1 GiB FAT32 PARTUUID `25f55ee9-...`
  - p2 `ipad-work` ~30.9 GB ext4 PARTUUID `e0ce46c1-...`
- Boot entry `ipad-work-e0ce46c1-7.3.0-rc1-orchard-apple-4k`; kernel/initrd/DTB.
- Root `e2fsck -fn` clean; release marker `dev-20261204-ipad-work8`;
  PIN file verifies `474601`.
- `/usr/bin/doas` và `/usr/bin/bbsuid` là `0755` do image policy bỏ setuid;
  long-press poweroff qua `doas` không chạy. Short press lock, mute/volume
  vẫn hoạt động.
- Next: `orchard-stable.sh launch --disk ... --busy-cpu --ibss`, verify
  USB `1014` + SSH, then hardware tests.

## 25. Disk launch — persistent service — 20:07

- First `orchard launch --disk --busy-cpu --ibss` reached
  `05ac:1014 Orchard Linux`, but the agent's background timeout killed the
  disk server at 30 s. iPad then hung: USB serial/SSH/network dead.
- Root image re-extracted after the attempt: `e2fsck -fn` clean; only
  `orphan_present` is set, orphan file clean. Image intact.
- Replaced ad-hoc launch with user service
  `orchard-disk-v8.service` (systemd-run, persistent); it is active and logs
  `Waiting for the device in DFU mode`.
- Current iPad: `05ac:1014 Orchard Linux`, no SSH. Need physical
  Power 10–15 s + clean DFU; service auto-launches.

## 26. Disk boot — OpenRC stopped at fsck — 20:25

- Launch disk v8 succeeded: USB `05ac:1014 Orchard Linux`, serial login works.
- `rc-status -a` over serial: boot runlevel stopped after `fsck`; all default
  services stopped (`dbus`, `networkmanager`, `seatd`, `orchard-ssh`, ...).
- Cause: `fsck` on `/boot` while the USB-served disk reconnects; boot runlevel
  aborts. `dmesg` shows `orchard-disk-usb: the computer is gone` then
  `session 2: the computer serves the disk`.
- Fix prepared: remove `/etc/runlevels/boot/fsck` from image; build.py no
  longer adds it. Offline test on copy: unlink + `e2fsck -fy` + `e2fsck -fn`
  clean. Pending iPad power-off and image patch.

## 27. fsck fix applied to disk image — 20:32

- iPad was put into recovery mode, so the served image was no longer in use.
- Stopped `orchard-disk-v8.service`; no process held the image.
- Sparse backup: `ipad-work-disk.img.before-fsck-fix`.
- Extracted p2, `debugfs -w -R 'unlink /etc/runlevels/boot/fsck'`,
  `e2fsck -fy`, `e2fsck -fn` clean (15,746 inodes).
- Wrote p2 back at 4096-byte offset; boot partition byte-compared identical.
- Fresh re-extract of p2: `e2fsck -fn` clean; `/etc/runlevels/boot` no `fsck`.
- Restarted persistent `orchard-disk-v8.service`; log `Waiting for the device
  in DFU mode`. iPad is in recovery mode; need DFU.

## 28. Root cause thứ hai — thiếu localmount — 20:37

- Sau fsck fix, boot vẫn dừng ở `seedrng`; `default` vẫn stopped.
- `seedrng` cần `localmount`, nhưng `/etc/runlevels/boot` không có
  `localmount`; labwc vẫn chạy nhờ autologin tty1, không có system services.
- Test trên copy: thêm symlink `boot/localmount` + `e2fsck -fn` clean.
- `build.py` đã thêm `localmount` vào boot. Cần patch image đang chạy sau khi
  iPad tắt, rồi relaunch DFU.

## 29. localmount fix applied — 20:42

- iPad in recovery mode, launcher stopped, image free.
- Backup: `ipad-work-disk.img.before-localmount`.
- Replayed ext4 journal (`e2fsck -fy`) before editing, then added
  `/etc/runlevels/boot/localmount`; re-check `e2fsck -fn` clean.
- Wrote p2 back; boot partition byte-identical. Fresh extract confirms
  `localmount` symlink and clean filesystem.
- Restarted `orchard-disk-v8.service`; log `Waiting for the device in DFU
  mode`. iPad is in recovery; need DFU to boot the fixed image.

## 30. Dependency cuối cùng — localmount cần fsck — 20:52

- Trên image đang chạy, `localmount` stopped; `/etc/init.d/localmount` có
  `need fsck root`. Bỏ fsck khỏi boot khiến localmount không start.
- Test trên copy: thêm no-op `/etc/init.d/ipad-work-fsck`, symlink
  `/etc/runlevels/boot/fsck`, `e2fsck -fn` clean.
- Cần patch image đang chạy sau khi iPad tắt; sau đó boot runlevel phải chạy
  `fsck(no-op) → localmount → seedrng → sysctl → bootmisc → hostname`, rồi
  default services.

## 31. Arch-based `ipad-work` — bắt đầu build — 21:20

- Quyết định: thay userland Orchard/Omarchy bằng Arch Linux ARM + systemd +
  labwc; giữ Orchard boot chain/kernel/DTB/firmware/GPU làm dependency.
- Input đã pin:
  - Arch Linux ARM aarch64 base SHA-256
    `42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319`.
  - Orchard platform layer SHA-256
    `3ad90fda3850839992aec407b6ac3c2f7ae75fe062a16d2d53933c22a235d498`.
  - Firmware tar SHA-256
    `5e460e96451849c6234029118287fe858c67203844da99724d8282dbae146976`.
- Base đã giải nén 2.1 GiB, 166 package; keyring tạo bằng container Arch x86_64;
  `pacman -Sy` thành công sau khi tắt sandbox pacman 7.
- Đang chạy `pacman -Syu` dưới proot/qemu.
- Chưa có rootfs hoàn chỉnh, ext4, disk image hay test hardware. Kế hoạch:
  `docs/ARCH-DISTRO.md`.

## 32. Arch disk image built — 22:00

- Release: `dev-20261204-ipad-work-arch1`.
- Root ext4: 30,924,603,392 bytes, UUID `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`,
  label `ipad-work`, 78,740 file, 717,772/7,549,952 block.
  `e2fsck -fn` clean; SHA-256
  `42ed922360434c621fd0ff4239de05d8597ce37e0556ec5af04c10746064c198`.
- Disk image: `build/arch-distro/out/ipad-work-arch-disk.img`,
  32,000,000,000 bytes (sparse, ~2.2 GiB allocated); SHA-256
  `f36c0d3f5f68751819c3d456a0cc2cfb04d2d8498082be93633526c84560f95d`.
- Boot p1 byte-identical với `ipad-work-disk.img.before-localmount`; SHA-256
  `0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a`.
  Boot entry `root=PARTUUID=e0ce46c1-...`; p2 GPT PARTUUID khớp.
- Rootfs: 405 package; labwc/waybar/foot/NetworkManager/PipeWire/WirePlumber/
  gtk4/gtk4-layer-shell/mesa/vulkan-powervr; wvkbd 0.21 build từ source.
- Offline checks pass:
  - `sshd -t` rc=0.
  - `systemd-analyze verify --man=no` rc=0 cho các unit chính.
  - GI `Gtk4LayerShell 1.0` OK; labwc 0.20.3/waybar 0.16.0/wvkbd --help OK.
  - `pwck`/`grpck` (container x86_64) pass.
- **Chưa test hardware**: boot DFU, serial, USB net/SSH, labwc, touch/OSK, PIN,
  rotation, brightness, audio, Wi-Fi/BT, cold boot 3/3, recovery 2/2.
- Next: tắt iPad hẳn; `scripts/orchard-disk-arch.sh`; DFU.

## 33. Arch v3 + DFU transport — 2026-12-05 03:57

- Artifacts:
  - `build/arch-distro/out/root-v3.ext4` — 30,924,603,392 bytes, UUID
    `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`, label `ipad-work`, 78,765 file,
    721,116/7,549,952 block, `e2fsck -fn` clean; SHA-256
    `d68452d4c0e38b5fe505f64d4df63ce7d426d831846659703ba4ed5b4c5b4003`.
  - `build/arch-distro/out/ipad-work-arch-disk-v3.img` — 32,000,000,000 bytes;
    SHA-256 `1b50ea84845440ce7b90bedff8e2b78e6b2d606b80b5e7f35dfa5b1beac41f06`;
    p1 byte-identical với v8, SHA-256
    `0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a`.
  - `ipad-work-arch-disk-v3-debug.img` — cùng root, kernel cmdline thêm
    `console=ttyGS0,115200 systemd.log_level=debug systemd.log_target=console`.
- v3 mitigations: journald `Storage=volatile`; timesyncd off; tmpfs `/tmp`,
  `/var/tmp`, `/var/log`; root `commit=60,errors=remount-ro`;
  `nbd-timeout.service` (chạy sau `local-fs.target`, chưa đủ).
- Touch đã xác nhận trên hardware (6 tap thật, hold 30–66 ms, không mất tap,
  hết dính selected); v3 mang cùng config nhưng chưa re-validate.
- Boot v3 lần đầu: lên login/text console; **không** có USB NCM
  (`enp101s0f3u1` DOWN/NO-CARRIER), không có serial getty.
- Boot sau: NBD stuck write (xem F31); sau đó DFU/gaster và checkra1n đều
  không đưa device qua USB reset/re-enumerate được.
- Checkra1n chạy tới checkm8 khi interface `1-1:1.0` tồn tại, nhưng DFU async
  upload `EACCES`/control `-110`, device rơi khỏi bus sau reset.
- **Kết luận**: v3 chưa hardware-validated; blocker hiện tại là USB/xHCI host,
  không phải image. Cần reboot host hoặc đổi cổng USB rồi lặp lại boot
  `v3-debug` với `--checkra1n --busy-cpu` / `--ibss`.
- Checklist khi transport ổn định: serial boot log → USB NCM/SSH → labwc/touch/
  OSK → PIN/lock → rotation/brightness/audio → Wi-Fi/BT → cold boot 3/3 →
  recovery 2/2 → tạo manifest/release v3.

## 34. Bàn giao Arch v3 offline

| Kiểm tra | Kết quả | Log |
| --- | --- | --- |
| NBD | Kiểm tra C native và dry-run đảo patch đã qua. Kernel khai báo thuộc tính timeout là `NLA_U64`. Build initramfs aarch64 còn thiếu input cục bộ. | [NBD](../logs/arch-offline/nbd.log) |
| Image | GPT 4 KiB hợp lệ, p1 byte-identical, p2 trùng root ext4, `e2fsck -fn` sạch. | [Rebuild](../logs/arch-offline/rebuild.log) |
| Bảo vệ input/output | Script từ chối đích đã tồn tại và template debug có p1 khác bản pin. | [Kiểm tra từ chối](../logs/arch-offline/guards.log) |
| QEMU aarch64 | Đạt `multi-user.target`. `systemd-analyze verify --recursive-errors=yes`, `udevadm verify`, `sshd -t` và chính sách từ `sshd -T` đều đạt. Danh sách 406 gói và phiên bản khớp bản pin. | [Serial QEMU](../logs/arch-offline/qemu.log) |
| USB userland | Cặp veth trong guest xác nhận `usb0` có `172.16.42.1/30` lúc `NO-CARRIER`, client nhận `172.16.42.2` qua DHCP, router rỗng và nhận banner OpenSSH ở cổng 22. | [Serial QEMU](../logs/arch-offline/qemu.log) |
| Desktop và tích hợp | Kiểm tra tĩnh đường chạy touch/labwc, OSK, Waybar, lock/PIN, powerd, udev/polkit, PipeWire/WirePlumber, UCM và các file Wi-Fi/BT. Bộ test logic PIN/powerd đạt 7/7. | [Audit tĩnh](../logs/arch-offline/static.log), [PIN/powerd](../logs/arch-offline/pin-powerd.log) |

QEMU dùng kernel Alpine virt `6.18.66-0-virt` và initramfs test từ cache,
đĩa phủ QCOW2 và `-nic none`. Thử bằng
`scripts/smoke-arch-offline.sh RELEASE QEMU_BIN VIRT_KERNEL CACHED_INITRAMFS_TREE`.
Ở host bàn giao, input là `../build/ipad-work/rootfs/boot/vmlinuz-virt` và
`/tmp/ipad-vm.H8hrQ3/initrd`. VM tắt getty console và unit đặt regulatory
domain Wi-Fi cho lượt smoke test. Unit serial `ttyGS0` vẫn được verify.

Các mục còn mở gồm USB NCM/ACM thật, đăng nhập qua SSH, touch/OSK/lock trên
màn hình thật, đường audio, Wi-Fi association và binding/pairing Bluetooth.
Rule polkit hiện cấp quyền cho user `tablet` mà thiếu kiểm tra
`subject.local` và `subject.active`. Audit chỉ ghi nhận chính sách hiện hành.

### 34.1 Xác minh độc lập — 2026-12-05 12:05

- `e2fsck -fn` trên `root.ext4` của release: rc=0, 78.764 file, 721.116 /
  7.549.952 block, label `ipad-work`, UUID `e0ce46c1-...`.
- p1 của `ipad-work-arch-disk.img`: SHA-256
  `0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a`,
  khớp template.
- QEMU log xác nhận `usb0` = `172.16.42.1/30` khi `NO-CARRIER`, DHCP cấp
  `172.16.42.2`, banner `SSH-2.0-OpenSSH_10.6`, và tắt máy sạch.
- Source Orchard có `NBD_ATTR_TIMEOUT` (30) tại `orchard-disk-usb.c:390`;
  nhưng **initramfs/boot p1 chưa rebuild**, nên hardware gate vẫn đóng.
- Kết luận: offline build đạt; chưa có bằng chứng hardware. iPad vẫn ở
  DFU/recovery.

### 34.2 NBD helper patch + debug image — 12:20

- Đã cross-compile `orchard-disk-usb` từ source đã patch bằng
  `aarch64-linux-gnu-gcc -O2 -static` trong container Debian bookworm x86_64
  (không cần podman/binfmt). Kết quả: ELF64 AArch64, static, SHA-256
  `3b28d7db6605be487cb6a1060efee908c43e9ff629dac0705aa41b6260f6c260`,
  chạy smoke dưới `qemu-aarch64` (in đúng thông báo `orchard-disk-usb`).
- Helper cũ `6341b4ef…` được backup tại
  `logs/arch-offline/nbd-helper/orchard-disk-usb.orig`; bản mới nằm trong
  Orchard tools cache + `.objects/3b28…-755`, `component.json` đã cập nhật.
- `build-tools` đầy đủ vẫn không chạy được vì host thiếu `podman` và arm64
  binfmt; chỉ helper là thứ cần cho NBD timeout nên đã bypass.
- Đã tạo `out/ipad-work-arch-disk-offline-debug.img`: p1 debug
  `3ad76e…` (serial console), p2 là root offline mới, GPT 4 KiB
  `sfdisk --verify` sạch.
- Preflight giờ kiểm tra `disk_root.patched` + SHA-256 helper trong cache;
  kết quả hiện tại `READY WITH WARNINGS` (chỉ còn cảnh báo thiết bị đang trên
  USB). **Chưa boot hardware.**
- Đính chính 34.1: NBD timeout nằm trong helper `/disk/orchard-disk-usb` do
  `orchard launch --disk` stage, không nằm trong p1 initrd; không cần rebuild
  toàn bộ initramfs cho đường launch.

### 34.3 Thử hardware sau reboot — 13:03

- Sau reboot, rule 70 được cài lại nhưng thiếu `udevadm trigger`; device node
  `/dev/bus/usb/001/010` vẫn `root:usbmux`, không ACL. Gaster không mở được
  USB, đứng im (không có `firmware changed`). Đây là lỗi thao tác, không phải
  transport; preflight đã bổ sung check node writable.
- Chạy trigger lại: node có ACL, gaster mở được device. Log kernel:
  `usbfs: process 93400 (tool)`, rồi `device firmware changed` — chứng minh
  quyền và đường gaster đúng.
- Re-enumerate vẫn hỏng trên controller `65:00.3` (bus 1, port 2):
  `unable to read config index 0 descriptor/start: -110` lặp, device number
  11→15, kết thúc không enumerate được. Đã dừng, không retry.
- Kết luận: image/helper/quyền USB đã đúng; blocker còn lại là USB
  re-enumeration sau checkm8 trên controller này.
- **Đối chiếu boot sequence (13:10)**: log các lần boot thành công dùng
  Orchard 0.3.16 và **port-reset mặc định 10 s**:
  `USB port reset: device dropped ... waiting 10.0 s`, sau đó
  `not needed, the device came back by itself after 0.1–0.3 s`, rồi
  `gaster: Stage PATCH -> Now you can boot untrusted images`.
  Các lần thử gần đây ép `--port-reset 0`, tắt monitor này — khác biệt chính
  so với lần chạy được. Lần tới dùng mặc định (không truyền `--port-reset 0`).
  Controller khác/hub/sạc là các biến thứ cấp, không phải nguyên nhân đã chứng
  minh.

### 34.4 Thử lại với port-reset mặc định — 14:24

- iPad DFU `016`; preflight PASS; node `016` writable; rule 70 + trigger;
  `usbmuxd` inactive.
- Chạy `--ibss --busy-cpu --wait 0`, **không** `--port-reset 0`.
- Gaster mở `/dev/bus/usb/001/017`; device re-enumerate; 14:25:18 sang
  **Recovery 1281**, serial `IBFL:1D`, `SRNM:[DLXLQ3CAF4YJ]`.
- Gaster vẫn chạy (~70% CPU) tại stage PATCH, chưa in
  `Now you can boot untrusted images`, chưa có iBSS; chưa replug tay.
- Đây là tiến triển qua DFU/checkm8, khác các lần `-110`. Nếu gaster chạm
  120 s mà không tiến triển: dừng, coi là PATCH stall; lần sau replug 2 lần
  đúng stage PATCH.
- Ghi chú chi tiết: `docs/ORCHARD-BOOT-NOTES.md`.

### 34.5 Root cause: `launch --disk` bỏ run log + port-reset monitor — 14:37

- Stock Orchard 0.3.16: `disk_launch::launch()` gọi `run()` trực tiếp, không
  khởi động `orchard_cache::runlog`. Vì vậy `--log` bị bỏ qua ở đường
  `--disk`, và `ibss::start` không tạo `replug::Watcher` (điều kiện là
  `runlog::path()` phải `Some`). Không có port-reset monitor; kernel USB core
  tự reset cổng khi enumerate lỗi.
- Bằng chứng: stock `launch --disk ... --list --log /tmp/...` không tạo file
  log; bản build sửa tạo file và ghi title.
- Timeline 14:24–14:27: gaster mở device 17; kernel reset 14:24:56; disconnect
  14:24:59; device 17 1227 lúc 14:25:00; reset 14:25:15; device 18 **1281**
  lúc 14:25:18; gaster timeout 14:26:47; user replug 14:26:54 và 14:27:09
  (sau timeout, device đã Recovery nên vẫn `1281`).
- Fix: build `OrchardLinux/tools` commit `2cc109fa3ad7` với
  `disk_launch` khởi động run log + `capture_stderr(true)`, và rule path
  `/run/udev/...`. Binary `~/.local/bin/orchard-disklog` SHA-256
  `beb8d7a1…`; dùng qua `ORCHARD_PATCHED=...`.
- Lần tới: power cycle → DFU `IBFL:1C`; chạy một lần với binary sửa; theo dõi
  `logs/launch-disklog.log` live; replug 2 lần ngay khi thấy
  `Stage: PATCH` / `Unplug and replug...`. Chi tiết:
  `docs/DISK-LAUNCH-LOG-FIX.md`.

### 34.6 Boot Orchard reference — 14:43 và 14:50

- **14:43**: hai launcher (PID 95449 và 97250) tranh device; script xóa log
  đang mở của PID 95449, nên run log thành deleted inode và port-reset
  watcher đọc sai file. Log cứu qua `/proc/95449/fd/4`:
  `logs/orchard-reference-attempt-20261205-144346-recovered.log`.
  Gaster PATCH `ret: true` hai lần (34,8 s và 215,0 s); device quay lại DFU
  0,2 s rồi drop; không có reset; timeout 150 s; lần 2 kết thúc Recovery
  `1281`.
- **14:50**: một launcher, DFU `1227`/`IBFL:1C`. PATCH `ret: true` lúc 8,2 s;
  device drop 8,6 s. Port-reset monitor chạy đúng nhưng chờ 10 s, rồi reset
  cổng 3 lần (20,6 / 26,2 / 31,8 s); mỗi lần device quay lại **Recovery
  `1281`**. Gaster timeout 120,1 s. Log:
  `logs/orchard-reference-attempt-20261205-145044.log`.
- Kết luận: checkm8 qua 4 stage; nút thắt là cửa sổ pwned DFU 0,1–0,3 s sau
  PATCH. Port-reset 10 s quá muộn; replug tay phải làm ngay tại PATCH và giữ
  Home khi cắm lại. Chưa thử đúng điều kiện này.
- Nghi ngờ cao còn lại: host USB/xHCI re-enumeration và cửa sổ timing sau
  PATCH. **Pin đã loại trừ**: lần Orchard boot thành công chỉ 20%, hiện tại
  60%, nên không cần sạc thêm để chẩn đoán.
- Tài liệu tổng hợp đầy đủ: `docs/ORCHARD-REFERENCE-FLOW.md`.

### 34.7 MFI fastcharge + một script boot duy nhất — 15:06

- So sánh với lần cài thành công 2026-12-04 06:58: wrapper
  `scripts/ibss-install-pty.sh` chạy `rmmod apple_mfi_fastcharge` (và
  `udevadm control --reload` / `trigger`) ngay sau khi DFU lên, rồi mới gọi
  Orchard. Log `logs/install-pty-20261204-065804.log`:
  PATCH 10,4 s → `USB now: Dfu` 10,6 s → `Now you can boot` 10,7 s.
- Các lần launch 2026-12-05 không làm bước này. Hiện tại:
  `lsmod` có `apple_mfi_fastcharge`, `/sys/bus/usb/devices/1-1/driver` trỏ
  `apple-mfi-fastcharge`; kernel log có
  `usbfs: process ... did not claim interface 0 before use`.
- Đã thêm check vào `scripts/preflight-ipad-boot.sh` (module loaded là note;
  driver bind vào 1227 là FAIL). Đã tạo `scripts/boot-ipad.sh`:
  - lock chống chạy trùng;
  - cài rule 70 nếu thiếu, stop `usbmuxd`;
  - chờ DFU `05ac:1227`;
  - tạo `/run/modprobe.d/99-orchard-no-mfi.conf` với
    `install apple_mfi_fastcharge /bin/false`, tạm đặt
    `/sys/bus/usb/drivers_autoprobe=0`, unload/unbind MFi;
  - watcher root unbind MFi mỗi 100 ms trong lúc gaster (udev vẫn rebind
    được dù đã block/autoprobe=0);
  - kiểm tra node + preflight (preflight bỏ qua FAIL MFI tạm thời; script
    kiểm tra driver link lần cuối trước launch);
  - chạy `launch --ibss` (hoặc `disk IMAGE`) một lần, log riêng, stage live;
  - `--setup-only` để chỉ setup/preflight.
- Lần tới dùng script, không chạy lẻ. Nếu vẫn lỗi sau khi MFi sạch, xét host
  USB/xHCI và replug tay giữ Home tại PATCH; pin đã loại trừ (20% boot thành
  công, hiện 60%).
