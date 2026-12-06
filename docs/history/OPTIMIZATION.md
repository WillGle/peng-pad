# Tối ưu hiệu năng — kết quả đo

Cập nhật: 2026-12-04. Mục tiêu: giữ **desktop đầy đủ + touch + gesture**, không
chỉ terminal. Số đo lấy trực tiếp trên iPad Air 1 (J71), Wi-Fi `Will`,
SSH qua `192.168.1.104`.

## 1. Trước / sau

| Trạng thái | RAM used | qs RSS | qs CPU | labwc RSS | Ghi chú |
|---|---:|---:|---:|---:|---|
| Full desktop, software (baseline) | 619–697 MB | 234 MB | 12–27% | 134 MB | qs Qt Quick software, 1536×2048 |
| Full desktop, software, omactivity killed | 631 MB | 234 MB | ~12% | 134 MB | omactivity từng ăn 33% CPU/128 MB |
| Minimal terminal (qs off) | 456–486 MB | — | — | 58 MB | foot + tmux + wvkbd; bàn phím ảo vẫn chạy |
| Full desktop, **GPU** (ổn định ~3 phút) | 769 MB | 230 MB | 12.9% | 50 MB | Zink/PowerVR A7, ảnh `screenshots/gpu-desktop.png` |

- Ảnh desktop software: [`screenshots/software-desktop.png`](screenshots/software-desktop.png).
- Ảnh minimal terminal: [`screenshots/minimal-terminal.png`](screenshots/minimal-terminal.png).
- Ảnh bàn phím ảo: [`screenshots/minimal-keyboard.png`](screenshots/minimal-keyboard.png).
- Ảnh desktop GPU: [`screenshots/gpu-desktop.png`](screenshots/gpu-desktop.png).

Cold boot 10:03 (GPU cached): qs RSS 193 MB; **5 s idle ~1% CPU**; average
12% tại 4 phút; RAM 702 MB used / 230 MB available; pin 19%, −1.24 A.
Startup desktop vẫn ~1–2 phút.

## 2. Những gì đã làm

- Bật GPU PowerVR A7 (xem [`GPU.md`](GPU.md)): `powervr.exp_hw_support=1`,
  login script tự probe và chọn `WLR_RENDERER=gles2`.
- Cài `openssh`, `tmux`, `mosh`, `perl`, `vulkan-tools`, `grim`.
- Wi-Fi `Will` kết nối bằng user `tablet` (polkit rule hoạt động); SSH qua
  Wi-Fi và USB đều được; tmux session `main` chạy.
- Sinh locale `en_US.UTF-8`, `vi_VN.UTF-8` (mosh-server cần locale).
- zram 1.8 GB đã có sẵn; swap dùng ~110–205 MB tùy desktop.
- Thử minimal session (labwc + foot + tmux + wvkbd) để đo mức tiết kiệm:
  giảm ~210 MB RAM và ~12% CPU so với qs, nhưng **không đủ chức năng** theo yêu
  cầu; đã khôi phục full desktop. Cấu hình minimal lưu ở
  `ipad-config/labwc-autostart.minimal` và `session-mode`.
- Tắt `omactivity` (33% CPU/128 MB) — không thấy tự chạy lại sau khi qs restart.

## 3. Những gì chưa giúp / cần lưu ý

- **Wi-Fi power save**: on/off không cải thiện ping (internet ~58 ms; LAN jitter
  cao do AP/host). Đã thử cả hai; khi sạc sẽ đặt lại on để tiết kiệm pin.
- **Portal/at-spi**: mask giúp giảm ~75 MB nhưng full desktop cần cho app/GTK;
  đã unmask/restore.
- **qs** vẫn là điểm nặng: startup GPU ~2 phút, warning thiếu `magick`,
  `hyprctl`, binding loop; CPU ~12.9% khi idle sau 3 phút. Cần tối ưu qs hoặc
  thay bằng shell nhẹ hơn nếu vẫn chưa mượt.
- **Pin/sạc**: laptop USB chỉ cấp `input_current_limit=500000` (500 mA), trong
  khi desktop ăn ~1.37 A → pin 16% và đang xả. Đây là blocker, không phải lỗi
  GPU. Dùng sạc tường 12 W và làm việc qua Wi-Fi.

## 4. Việc tiếp theo (sau khi sạc ≥40%)

1. Đo cảm giác touch/gesture trên desktop GPU; chụp thêm ảnh khi qs đã ổn định.
2. Tối ưu qs: tắt animation/blur, sửa binding loop, cài `imagemagick` (magick),
   bỏ các lệnh `hyprctl` không dùng; đo lại CPU/startup.
3. Thêm gesture thật sự cho touch (ví dụ `lisgd`: swipe 3 ngón đổi workspace,
   swipe cạnh trái back, swipe cạnh dưới home) và kiểm tra với labwc.
4. Test cold boot 3/3 + recovery 2/2 với GPU; ghi log.
5. Chỉ sau đó mới cân nhắc fork userland/image riêng.

## 5. Kết quả tối ưu A — 2026-12-04 14:26–14:33

- E1 startup (14:26, qs mới): qs 70% CPU/5 s, average 62%, RSS 207 MB; labwc
  9.1%; `udiskie` 69 MB/7.9%; PSI CPU some 55%; IO full avg60 42.96; GPU
  `GPU desktop (cached)` (cold boot **2/3**).
- Tắt `udiskie` (không cần cho thin client): RSS 26 MB, used 718→705 MB.
- Cài `imagemagick`: `magick identify` hoạt động; warning `magick` trong qs log
  biến mất.
- Wallpaper gốc **6688×3764, 3.9 MB** → downscale **1536×2048, 354 KB**
  (backup `.orig`). qs warm restart:
  - RSS 285→264 MB; RAM used 758→662 MB; available 174→270 MB.
  - qs idle 5 s vẫn **1%**; average 11.4% tại 96 s (startup spike vẫn còn).
- Kết luận bước này: giảm RAM/IO nền, nhưng **startup qs vẫn nặng**; cần đo
  touch-to-photon/interaction và cân nhắc shell nhẹ hoặc lazy-load sâu hơn.

### E2 touch — 14:35

- 227 events từ `/dev/input/event2`; `BTN_TOUCH`, `ABS_MT_POSITION`, IRQ
  `apple-z2` 65→65, không reset thêm.
- Pin 67%, temp 40.6°C, current −1.27 A; qs private dirty 154 MB / clean 88 MB,
  RSS ~280 MB. Cảm giác/gesture: chờ user xác nhận.

### E3.1 — QSG frame timing (chưa có số, 14:41)

- 14:41:32 khởi động qs với `QSG_RENDER_TIMING=1`; log nằm trên iPad tại
  `/run/user/1000/omarchy-shell-timing.log`.
- ~14:42 user bị khoá; qs timing bị kill lúc đang khoá, qs thường chạy lại
  nhưng thiếu `OMARCHY_TOUCH_MODE=1`; 14:47–14:48 iPad mất Wi-Fi/USB (F22).
- Vì vậy **chưa có p50/p90/p99 frame interval** cho thao tác vuốt. Không kết
  luận đạt/không đạt.
- Công cụ đã sẵn sàng: `scripts/parse-qs-timing.py` (đã test với log mẫu) và
  `scripts/ipad-pull-timing.sh` (pull + parse, read-only). Khi iPad lên lại và
  desktop mở, chạy `scripts/ipad-session.sh restart-qs --timing`, cho user
  vuốt/tap, rồi pull/parse.

## 6. Baseline inventory cho distro mới — 15:07

Nguồn: `logs/inventory-20261204-150758.log`; tổng hợp:
`docs/NEW-DISTRO-COMPONENTS.md`.

- CPU 2× Cyclone 1.4 GHz, RAM 932 MB, zram 1.8 GB (đã dùng ~233 MB swap).
- Kernel boot **1 min 8.9 s** + userspace **7.8 s**; qs startup ~60–90 s;
  tổng đến desktop dùng được ~2–3 phút.
- qs idle 5 s ~1%, RSS ~259 MB; labwc ~66 MB.
- Module phần cứng: `powervr`, `apple_z2`, `brcmfmac`/`apple_a7_wlan`,
  `hci_uart`/`btbcm`, `snd_soc_cs42l81`/`snd_soc_apple_s8000_mca`,
  `apple_oscar`/`tsl2583`, `asp`.
- Firmware 1.9 MB; modules 27 MB. Boot entry dùng
  `linux-orchard-apple-4k` + `s5l8960x-j71.dtb` + `root=PARTUUID=...`.
- Wi-Fi 5 GHz (ch 40, 40 MHz), ping Wi-Fi 4.5 ms; USB NCM 2.0 ms.
- Pin 62–64%, `Discharging` ~−0.1 A khi idle, temp 39–40°C; sạc 1.5 A nhưng
  chưa net dương ổn định.
- QSG startup sample (không phải lúc vuốt): swap p50 ~33 ms, max ~224 ms;
  cần đo lại khi có touch thật.

## 7. Tương tác thật + minimal shell — 15:20–15:38

### 7.1 Touch + QSG trong lúc vuốt (qs GPU)

- 90 s probe: 183 touch events, 10 lần chạm, không reset `apple-z2`.
- Segment tương tác (sau 185 dòng startup):
  - cửa sổ chính: render interval p50 208 ms, p90 5 758 ms (có khoảng nghỉ
    giữa các lần vuốt), frame total p50 17 ms/p90 76 ms;
  - các cửa sổ panel: swap p50 25–41 ms, **p90 102–115 ms**, max 215 ms;
  - renderer/QML render gần 0 ms; sync p90 1–5 ms.
- vmstat 33 mẫu: **idle 80.6%**, us 6.3%, sy 6.8% → không CPU-bound.
- User: “rất lag”.

### 7.2 Toggle control center tự động (qs GPU)

- 12 lần mở/đóng, 1.2 s/lần:
  - render interval p50 188–195 ms (**~5 fps**), p90 810–904 ms;
  - frame total p50 7–9.5 ms, p90 45–101 ms;
  - swap p50 7–9 ms, **p90 44–101 ms**, max 103 ms.
- qs RSS 266 MB; render QML ~0 ms → thời gian nằm ở swap/scanout.

### 7.3 qs software renderer (cùng bài toggle)

- `QT_QUICK_BACKEND=software`, `LIBGL_ALWAYS_SOFTWARE=1`, qs RSS **242 MB**.
- 154 lần `time in renderer` trong cửa sổ toggle; renderer total p90 **29.7 ms**,
  p99 53.5 ms, max 142 ms.
- Software không xuất `syncAndRender/swap`; số frame render nhiều hơn cửa sổ
  chính GPU (~154 vs ~56) nhưng mỗi frame CPU tốn ~30 ms. Cần đo frame interval
  riêng trước khi kết luận software nhanh hơn.

### 7.4 Minimal shell: labwc + foot, không qs

- Tắt qs, chạy foot full-screen in giờ 20 Hz trong 25 s:
  - labwc **9% CPU/5 s**, foot 5% CPU, foot RSS 34 MB;
  - RAM **515 MB used / 417 MB available** (qs: 714/218); swap 326 MB;
  - ảnh terminal: 17 dòng timestamp trải 0.956 s → **~16.5 cập nhật/s**, liên tục.
- Đây là floor: compositor/scanout làm được ~16 Hz full-screen text, trong khi
  qs panel animation chỉ ~4–5 fps.

### 7.5 Kết luận Level 1 (chốt 15:40)

> **Đính chính 16:06**: mục 2–4 dưới đây dựa trên terminal 16.5 Hz **bị client
> giới hạn**. Xem §7.8: labwc pixman/gles2 đạt **60 Hz** với client 60 Hz;
> **qs mới là nút thắt**, không phải display/compositor.

1. **Bỏ qs/Quickshell khỏi userland đích.** qs là nút thắt lớn nhất: 60–90 s
   startup, 266 MB RSS, 4–5 fps khi mở panel, swap 78–101 ms p90.
2. **Giữ Orchard boot/kernel/DTB/firmware/GPU + labwc**; thay qs bằng shell nhẹ
   (foot/tmux + layer-shell bar/launcher). Floor minimal: 515 MB RAM, labwc 9%
   CPU.
3. **Display path không phải giới hạn**: VT2 labwc pixman/gles2 đều 60 Hz;
   simpledrm/DRM đạt 170 Hz page flip, fb 2 GB/s. Không cần driver display mới
   cho 60 Hz cơ bản.
4. **Thí nghiệm tiếp theo trước khi build rootfs**:
   - minimal shell (không qs) trên VT2: foot/tmux + layer-shell;
   - touch/gesture/OSK/lock/brightness/rotation;
   - đo idle 15 phút + remote SSH/tmux/mosh trên minimal session.

### 7.6 Latency/framebuffer/strace — 15:44–15:52

- **Raw framebuffer**: 12.58 MB ghi trong **6.11 ms avg** (~**2.06 GB/s**,
  min 5.0 ms, max 11.2 ms). Đường memory/panel không phải nút thắt.
- **Output latency**: foot in epoch 20 Hz; 3 lần chụp `grim`:
  - frame cuối trên màn hình **53 ms** trước `grim` start;
  - `grim` tự mất 1.5–1.6 s (PNG 1536×2048), nên 53 ms là upper bound của
    latency hiển thị tại thời điểm chụp.
- **Terminal**: ~16.5 cập nhật/s; user vẫn thấy “worse than e-ink”.
- **strace labwc** trong lúc toggle control center 8 lần:
  - ioctl chậm nhất **13.9 ms** (`DRM_IOCTL_GEM_CLOSE`); không có block 100 ms;
  - hàng trăm/nghìn `DRM_IOCTL_SYNCOBJ_TRANSFER`, `PRIME_HANDLE_TO_FD`,
    `SYNCOBJ_CREATE/DESTROY/TIMELINE_WAIT`, `DMA_BUF_IOCTL_EXPORT_SYNC_FILE`,
    `DRM_IOCTL_PVR_VM_MAP` — overhead Zink/GBM/PowerVR mỗi frame;
  - labwc main thread phần lớn `do_epoll_wait`; render thread làm việc.
- **Kết luận**: output path 53 ms/2 GB/s là đủ; nút thắt là **frame
  production/presentation của compositor + GPU/Zink/GBM**, không phải qs đơn
  thuần và không phải framebuffer. Terminal 16.5 Hz vẫn chưa đạt 60 Hz.
- **Pixman test live thất bại**: xem F24; session rơi vào
  `omarchy-session-failed`, đã recovered bằng F17. Chưa có số pixman.

### 7.7 DRM page flip trên VT2 — 15:56

- `openvt -c 2` + `modetest -M simpledrm -s 39@37:1536x2048 -v`:
  **164–175 Hz page flip** (steady ~170 Hz; vài mẫu đầu 88–134 Hz lúc khởi động).
- Panel mode vẫn 1536×2048@60; simpledrm không throttle theo vblank, nên đây là
  **tốc độ submit page flip**, không phải refresh photon. Nhưng nó chứng minh
  kernel/DRM có thể submit >> 60 Hz, trong khi labwc chỉ 5–16.5 Hz.
- VT2 trả về tty1 an toàn; session VT1 (labwc/qs) nguyên, lock=false.
- Kết luận đúng (xem §7.8): DRM/display đủ nhanh; labwc pixman/gles2 đạt 60 Hz
  với client 60 Hz. **qs/Qt Quick mới là nút thắt**, không phải
  compositor/display. Hướng Level 1: bỏ qs, giữ labwc; xem
  `docs/COMPOSITOR-PATH.md`.

### 7.8 Đính chính — VT2 60 Hz (16:06)

- Test 16.5 Hz trước đó **bị giới hạn bởi client**: `foot` chạy
  `while :; do date +%s.%N; sleep 0.05; done` ≈ 15 Hz, không phải compositor.
- VT2 labwc **pixman** + fastclock 60 Hz (`sleep 1/60`):
  - timestamp cách nhau **16–17 ms**, trải ~1.31 s cho ~80 dòng → **~60 fps**;
  - labwc 31% CPU / 55 MB; foot 37% CPU / 42 MB.
- VT2 labwc **gles2** + fastclock 60 Hz:
  - timestamp cách nhau **16–17 ms**, ~1.29 s cho ~80 dòng → **~60 fps**;
  - labwc 22.5% CPU / 92 MB; foot 7.8% CPU / 26 MB.
- Kết luận đúng: **display/DRM/labwc làm được 60 Hz** với client đơn giản.
  qs panel ~5 fps là do **qs/Qt Quick/QML + GPU path**, không phải labwc/scanout.
- Level 1: **bỏ qs**, giữ labwc + shell nhẹ; không cần compositor/display driver
  mới để đạt 60 Hz. Chọn gles2 (ít CPU, nhiều RAM) hay pixman (nhiều CPU, ít RAM)
  tùy mục tiêu pin/RAM.

## 8. Minimal desktop prototype — 17:35

- VT2: labwc **pixman** + waybar + foot/tmux, không qs; VT1 (qs) giữ nguyên.
- Bar 768×52: **APPS**, **TERM**, clock, pin 64%, USB, CPU 7%, RAM 1G.
- `ps`: labwc 56 MB / 3.6% CPU; waybar 57 MB / 3.3%; foot 37 MB / 1.4%.
- Ảnh: `logs/minimal-desktop-pixman-20261204-173509-1.png`.
- Đây là shell Level 1 tối thiểu: không qs, bar cảm ứng, terminal tmux,
  launcher fuzzel (APPS), thêm foot (TERM).
- Tiếp theo: wvkbd OSK + nút KBD, mako, lock, touch/rotation, app thật.

### 8.1 OSK + terminal thật trên VT2 — 17:49

- VT2: labwc **pixman** + waybar layer `top` + foot **maximize** (không fullscreen,
  `serverDecoration=no`) + wvkbd + tmux. Bar 768×52 ở scale 2.
- Sửa lỗi: foot 1.28 dùng `[colors-dark]`, không phải `[colors]`; foot.ini mới
  validate bằng `foot -C` (rc=0). Không còn titlebar; terminal nằm gọn dưới bar.
- wvkbd hiện **768×270** (58 layouts), tmux status bar ngay trên bàn phím.
  Ảnh: `logs/minimal-desktop-pixman-20261204-174915-1.png`.
- `wtype` gõ `echo OSK-OK-174926` + Enter vào foot; tmux capture-pane và ảnh 2
  xác nhận output `OSK-OK-174926`:
  `logs/minimal-desktop-pixman-20261204-174915-2.png`.
- `ps`: labwc 58.7 MB/2.1%, waybar 50.5 MB/1.9%, foot 30.2 MB/0.9%.
- `openvt` rc=0, VT2 được giải phóng sạch (không còn tmux server giữ tty2);
  VT1 qs/labwc nguyên. Mako bị bỏ qua trên VT2 vì VT1 đang giữ
  `org.freedesktop.Notifications`; session đích chỉ có một mako.
- Touch thật (tap key) chưa chốt; bước tiếp theo là log `libinput` khi tap.

## 9. QEMU rootfs Level 1 — 18:19

- Alpine 3.24.4 rootfs 599 MB/393 packages: OpenRC, seatd, dbus, eudev,
  NetworkManager, BlueZ, iio-sensor-proxy, labwc 0.20, waybar 0.15,
  foot 1.27, wvkbd 0.19.4, mako, swaybg, fuzzel, swaylock.
- Rootfs boot thẳng bằng initramfs (cpio.gz 223 MB) + `linux-virt` trong QEMU:
  OpenRC mount /proc,/run,/dev,/sys; udev/dbus/bluetooth/iio-sensor-proxy/
  NetworkManager/seatd/sshd/local start.
- Session: **labwc pixman** + waybar 768×52 + foot/tmux + wvkbd + mako;
  `dbus-run-session` bắt buộc cho waybar/mako. `WLR_RENDERER=pixman` tránh lỗi
  virtio_gpu/EGL.
- Ảnh: `docs/screenshots/qemu-rootfs-session-20261204-1819.png`,
  `docs/screenshots/qemu-rootfs-osk-20261204-1819.png`.
- Chi tiết + lệnh boot: `docs/QEMU-ROOTFS.md`.
- Chưa test: disk boot, touch thật, rotation/brightness/audio/Wi-Fi/BT/GPU,
  lock/PIN, tích hợp Orchard release.

### 8.2 Touch OSK — chưa chốt (17:52)

- Chạy touch mode 60 s trên VT2, OSK hiện, `evtest /dev/input/event2` không
  thấy `BTN_TOUCH` (`touch_seen=0`). Nguyên nhân: không có tap thật trong
  khung 60 s, không phải lỗi driver/OSK.
- Cần tap KBD + một phím OSK khi có người ở máy; harness đã sẵn
  `scripts/ipad-minimal-desktop.sh pixman 90 touch`.

### 8.3 Touch OSK lần 2 — 18:25

- Chờ 90 s, OSK hiện, `evtest` vẫn không có `BTN_TOUCH` (`touch_seen=0`).
- Cần tap thủ công khi có người ở máy; đây là gate duy nhất chưa xác nhận.
