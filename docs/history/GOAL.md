# Goal — iPad Air 1 thành mini laptop remote-work

> **Đã được thay thế bởi [`/goal.md`](../goal.md) (2026-12-04).** Tài liệu này
> giữ để tra lịch sử; khi mâu thuẫn, `goal.md` ở root là nguồn chính. Bản cũ
> giả định “không GPU” và terminal-only, không còn đúng sau khi GPU PowerVR A7
> chạy được và yêu cầu chuyển sang desktop đầy đủ + touch/gesture.

## Tuyên bố mục tiêu

Biến iPad Air 1 (`iPad4,1`, board `j71`, A7, 1 GB RAM, không GPU) đang chạy Linux
thành một **remote-work thin client** ổn định và nhanh nhất trong giới hạn phần cứng:

- Userland tối giản, không Quickshell/systemd bloat.
- Terminal + SSH/tmux/mosh là công cụ chính.
- GUI nặng (browser, IDE, chat, desktop) chạy **remote** qua Waypipe/FreeRDP/VNC.
- Đọc EPUB/PDF và web nhẹ bằng công cụ local nhẹ (Folio, zathura, WebKit).
- Tự build image mới dựa trên **Orchard kernel/boot chain**, thay userland.
- Dùng Rust cho các thành phần tự viết nếu nó giảm CPU/RAM hoặc tăng độ tin cậy.

Điểm mấu chốt: **không cố làm local chạy mượt web app nặng**. 1 GB RAM + không GPU
là giới hạn vật lý; giá trị của dự án là biến máy thành thiết bị nhập liệu/hiển thị
tốt, đẩy việc nặng sang máy khác.

## Định nghĩa "hoàn thành"

### Bắt buộc

1. **Boot an toàn**
   - Cold boot: DFU → `orchard launch --ibss` → Linux, lặp lại ít nhất 3 lần.
   - Warm restart bằng kexec hoạt động, không cần DFU.
   - Đường restore iPadOS 12.5.8 được xác minh còn ký; IPSW + SHA-256 có trong repo.
   - Không sửa BootROM/iBSS/iBEC/m1n1/kernel; chỉ thay GPT/boot/root.

2. **Session tối giản**
   - Alpine (hoặc Arch minimal) + OpenRC, không Quickshell, không systemd.
   - labwc + foot + tmux + ssh/mosh + on-screen keyboard + lock nhẹ.
   - Idle (không browser): RAM dùng < 300 MB, swap < 200 MB, CPU idle < 5%.
   - Terminal gõ/chạy lệnh không giật, không thrash.

3. **Remote work**
   - SSH/tmux/mosh tới máy remote ổn định qua Wi-Fi và USB.
   - Waypipe hoặc FreeRDP/VNC mở được app GUI remote; đo latency/CPU/RAM.
   - Audio (mic/loa) hoạt động cho call audio; camera local được ghi rõ là không có.
   - Bluetooth keyboard/mouse pair và hoạt động.

4. **Đọc và web nhẹ**
   - Folio mở EPUB; zathura/mupdf mở PDF.
   - WebKit nhẹ (Epiphany/Surf/MiniBrowser) mở Wikipedia/docs; đo CPU/RAM.
   - Firefox chỉ dùng khi cần; hiệu năng được ghi nhận, không hứa mượt.

5. **Image tự build**
   - Dựa trên Orchard kernel/boot/firmware + rootfs tối giản.
   - Build reproducible; có script build + manifest.
   - Test trong QEMU/disk image và/hoặc RAM payload **trước khi ghi lên iPad**.
   - Cài bằng `orchard install` với một lần DFU; rollback/reinstall Omarchy có script.

6. **Rust userland (nếu dùng)**
   - Launcher/session supervisor static `aarch64-unknown-linux-musl`.
   - Đo được CPU/RAM thấp hơn Quickshell; không leak.
   - Không thay thế labwc/WebKit/Firefox/kernel bằng Rust.

### Không nằm trong goal

- 60 fps local Firefox/Chromium với Slack/Teams/Meet/Google Docs.
- Video call dùng camera của iPad (không có driver camera).
- USB host, Ethernet dây, USB hub/camera/storage.
- GPU acceleration / hardware video decode.
- Untethered boot (checkm8 trên A7 là tethered).
- Viết lại m1n1/kernel/driver/browser/compositor bằng Rust.

## Baseline scout — 2026-12-04

Dữ liệu dưới đây là **mốc đối chiếu** cho image tối giản sau này. Mọi con số đo
trên Omarchy A 0.4.8, kernel `7.3.0-rc1-orchard-apple-4k`, 932 MiB RAM, không GPU.

### 1. Desktop / bộ nhớ

| Trạng thái | RAM used | Swap used | Ghi chú |
|---|---:|---:|---|
| qs + omactivity + Firefox | 805 MB | 866 MB | qs 205 MB, omactivity 133 MB, labwc 91 MB |
| Tắt omactivity | 811 MB* | 740 MB | Firefox swap-in lại |
| Tắt Firefox | 623 MB | 548 MB | qs còn 208 MB |
| Tắt qs | **399 MB** | **336 MB** | free 452 MB, available 533 MB; labwc+foot |

\*RAM used tăng tạm do page được kéo từ swap về. Log:
`logs/hwcheck-auto-20261204-075101.log`,
`logs/hwcheck-compare-20261204-075240.log`.

**Kết luận:** qs + app nền là nguyên nhân chính; không phải thiếu RAM vật lý.

### 2. Stress có kiểm tra kết quả

| Bài | Kết quả |
|---|---|
| CPU SHA-256 32 MiB, 2 core, 60 s | PASS, mọi hash khớp |
| RAM 128 MiB ×2 pass | PASS, không mismatch (chỉ vùng cấp phát được) |
| Storage 128 MiB ghi + fsync + đọc lại | PASS, hash khớp; write 2.75 s (~46 MB/s) |
| Storage read | 0.30 s, có thể từ page cache — chưa phải raw read |
| Nhiệt | pin 35.6 → 38.5°C |
| Xung CPU | 1.392 → 1.128 GHz dưới tải; idle 840 MHz |
| Load | tối đa 1.54; không panic, không tắt máy |
| Pin dưới tải | 29%, −1.7 A, 3.695 V |

Log: `logs/hwcheck-stress-20261204-075429.log`.

### 3. Touch, audio, display

- Touch idle: **30 event**, reset controller **7 → 7**.
- Touch dưới CPU load: **50 event**, reset **7 → 7**, nhiệt 35.9 → 37.5°C.
- 7 reset trước đó xảy ra đúng lúc qs+Firefox ngốn RAM/swap; không tái diễn khi
  qs/Firefox tắt. `apple-z2-irq` counter luôn 0 nhưng event vẫn đủ → counter
  không đáng tin, không phải lỗi touch.
- Audio: tone phát OK; mic record 4.9 s, peak 10000.
- Display: 1536×2048, 32 bpp, simple framebuffer; compositor output enabled,
  transform 90, scale 2.0.

### 4. GPU — cơ hội lớn nhất

`powervr` nhận đúng A7 GPU nhưng từ chối:

```text
powervr 201000000.gpu: A7 GPU: CORE_REVISION 0x00014600 CORE_ID 0x011b0403
powervr 201000000.gpu: [drm] *ERROR* Unsupported GPU! Set 'exp_hw_support' to bypass this check.
powervr 201000000.gpu: error -ENODEV: device init
```

Module có parameter `exp_hw_support` (đang rỗng/0). Cần test `exp_hw_support=1`
trong RAM payload trước; nếu lên được render node/GPU thì đây là bước nhảy hiệu
năng lớn nhất còn lại. Không sửa kernel/boot chain để làm việc này.

### 5. Nguồn, suspend, mạng

- Pin 29%, **Discharging**; laptop USB chỉ fallback ~500 mA, driver báo
  `battery outside the charging window; holding the fallback`. Cần sạc tường.
- `logind` có `IdleAction=ignore`; các lần suspend trước do qs. Khi qs tắt,
  máy không tự suspend → remote session không bị ngắt.
- USB NCM: `172.16.42.1`, SSH OK.
- Wi-Fi: scan thấy `Will` 2.4/5 GHz; **connect thất bại**:
  `Error: Failed to add/activate new connection: Not authorized to control networking.`
  Đây là polkit/NetworkManager authorization, không phải lỗi Wi-Fi. Custom image
  phải thêm rule cho user `tablet` hoặc cấu hình mạng bằng root trước.
- Bluetooth: controller bật, chưa pair thiết bị.
- Folio khi launch từ SSH lỗi Qt platform plugin do thiếu env Wayland; không phải
  lỗi phần cứng.

### 6. Ý nghĩa cho goal

- Mục tiêu idle không browser: **RAM < 300 MB, swap < 200 MB, CPU < 5%** là khả thi
  nếu bỏ qs/omactivity/Firefox; hiện tại qs-off đã đạt 399 MB/336 MB, cần thêm
  khoảng 100 MB nữa từ base image.
- Custom image phải **không chạy Quickshell**; nếu cần bar/launcher thì dùng Rust
  layer-shell nhẹ.
- Phải xử lý polkit cho NetworkManager (Wi-Fi) ngay từ image.
- Phải có cơ chế sạc/nguồn rõ ràng; không dựa vào cổng USB laptop.
- `exp_hw_support` là R&D ưu tiên sau khi có root; test trong RAM payload.

## Ràng buộc

- 1 GB RAM, không GPU, simple framebuffer 1536×2048, software rendering.
- Cold boot cần DFU + host; pin cạn = cần host.
- Không camera, không USB host, không hardware decode dùng được.
- Nóng/tải cao có thể vẫn xả pin dù cắm sạc.
- Touch có thể hiccup khi thiếu RAM; giảm áp lực bộ nhớ là cách xử lý.
- Mọi thay đổi phải test trước; ưu tiên RAM payload/QEMU/disk image.

## Các phase

| Phase | Nội dung | Điều kiện qua phase |
|---|---|---|
| 0 | Tài liệu hóa thiết bị/boot chain; baseline test | Docs + log đầy đủ |
| 1 | Root access, test package/minimal session/remote stack trên hệ đang chạy | Có số đo CPU/RAM/latency; không ghi đè boot |
| 2 | Build image tối giản; test QEMU/disk + RAM payload | Image boot được, installer chạy, không mất dữ liệu |
| 3 | Cài image lên iPad (một DFU); test hardware/performance | Boot 3 lần, remote work dùng được |
| 4 | Rust launcher/session; tối ưu tiếp | Static binary, thay qs, số đo tốt hơn |
| 5 | R&D tùy chọn: giảm resolution, browser nhẹ hơn, remote GUI tốt hơn | Có kết quả đo rõ ràng |

## Tiêu chí đo

- `free -m`, `zramctl`, `swapon`, `/proc/pressure/*`, `vmstat 1`.
- `ps -eo pid,pcpu,rss,comm --sort=-rss`.
- Thời gian boot cold/warm; số lần DFU thành công.
- Latency SSH (`ssh -c true` lặp 10 lần), throughput Wi-Fi, latency remote GUI.
- Pin: %/giờ khi idle và khi remote work; nhiệt độ.
- Không có `kswapd0` > 10% CPU khi idle; không có process `D` kéo dài.

## Nguyên tắc an toàn

1. Không ghi BootROM/firmware Apple; chỉ GPT/boot/root.
2. Backup `/home/tablet`, config, secrets ra host trước khi flash.
3. Test image trong QEMU/disk trước; test rootfs trong RAM payload nếu được.
4. Giữ IPSW + host + cáp + DFU combo trong suốt quá trình.
5. Mỗi lần chỉ thay một lớp; ghi log trước/sau.

## Liên kết

- [`GOAL-REVIEW.md`](GOAL-REVIEW.md) — đánh giá độc lập, blocker và đề xuất chỉnh goal
- [`DEVICE.md`](../DEVICE.md)
- [`BOOT-CHAIN.md`](../BOOT-CHAIN.md)
- [`TEST-PLAN.md`](../TEST-PLAN.md)
- [`CUSTOM-DISTRO.md`](CUSTOM-DISTRO.md)
