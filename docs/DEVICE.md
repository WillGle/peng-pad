# iPad Air 1 (iPad4,1 / j71) — hồ sơ thiết bị

Tài liệu này ghi lại **đúng chiếc máy đang được dùng** (không phải spec chung),
các thay đổi đã thực hiện, và giới hạn thực tế của nó. Các tài liệu liên quan:

- [`BOOT-CHAIN.md`](BOOT-CHAIN.md) — Orchard/checkm8/m1n1 boot chain.
- [`TEST-PLAN.md`](TEST-PLAN.md) — kiểm thử trước khi cài lại/viết distro mới.
- [`CUSTOM-DISTRO.md`](CUSTOM-DISTRO.md) — kiến trúc image tối giản dự kiến.

## 1. Danh tính

| Trường | Giá trị |
|---|---|
| Model | iPad Air (Wi-Fi), `iPad4,1` |
| Board | `j71` |
| SoC | Apple A7 `S5L8960X`, CPID `0x8960`, board ID `0x10` |
| CPU | 2× Cyclone, ARMv8-A 64-bit, 4 KiB page, tối đa ~1.4 GHz |
| GPU | PowerVR G6430 (không có driver Linux dùng được) |
| RAM | 932 MiB (1 GB LPDDR3, hàn chết) |
| Màn hình | 9.7" IPS, framebuffer **1536×2048**, 32 bpp, stride 6144 |
| Touch | Apple Z2/N1 trên SPI2, dùng đường J72; có reset controller khi lỗi |
| Wi-Fi | BCM43241 trên HSIC (`brcmfmac`) |
| Bluetooth | BCM4324B5 trên UART1 (`hci_bcm`) |
| Audio | CS42L81: loa, 2 micro; hoạt động |
| Cảm biến | Gia tốc/kế góc qua M7 (`apple-oscar`), cảm biến sáng CT819 |
| Pin/sạc | BQ2754x trên UART5 HDQ; có charging control |
| USB | Device mode: CDC NCM (`usb0`) + serial `ttyACM`; **không có USB host** |
| Camera | Không có driver |
| Touch ID | Không có (Home button thường) |
| Cellular | Không (bản Wi-Fi) |
| ECID | `0x000005b42bbeff90` |
| Serial | `DLXLQ3CAF4YH` |
| iPadOS gốc | 12.5.8 (16H88), IPSW `iPad_64bit_12.5.8_16H88_Restore.ipsw` |
| IPSW SHA-256 | `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3` |

### Linux đang cài

> **Cập nhật 2026-12-05:** bản đang chạy là `peng-pad` (Arch Linux ARM,
> host-backed NBD), không phải Omarchy A trên internal storage. `asp0n1` hiện
> là APFS/iPadOS sau restore; **có thể xoá khi cài Linux toàn đĩa**. Đường lui
> là IPSW + `idevicerestore` khi Apple còn ký; xem
> [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md). Bảng dưới là bản Omarchy lịch sử;
> số đo mới nằm trong [BENCHMARKS-20261205.md](BENCHMARKS-20261205.md).

| Trường | Giá trị |
|---|---|
| Distro | Omarchy A 0.4.8-1 (Arch Linux ARM + Omarchy desktop) |
| Kernel | `7.3.0-rc1-orchard-apple-4k` |
| Platform | `apple-4k` (4 KiB page) |
| DTB | `s5l8960x-j71.dtb` |
| Desktop | labwc + Quickshell (`qs`) + `omarchy-keyboard` |
| Boot | Tethered: DFU → checkm8 → m1n1; mỗi lần khởi động nguội cần host |
| Root | `/dev/asp0n1p2` ext4, 14 GB |
| Boot | `/dev/asp0n1p1` vfat, 1 GB |

## 2. Trạng thái tính năng

Trạng thái dưới đây là **tổng hợp từ tài liệu Orchard cho j71 và các lần đo
trên chính máy này**. Không có nghĩa mọi thứ đã được kiểm tra lại sau lần cài
cuối; các mục cần test lại nằm trong `TEST-PLAN.md`.

| Tính năng | Trạng thái | Ghi chú / bằng chứng |
|---|---|---|
| Display | ✅ | `simple-framebuffer` 1536×2048; desktop chạy CPU; không có DRM/GPU desktop |
| GPU desktop | ❌ | `powervr 201000000.gpu: error -ENODEV: device init`; chỉ có `/dev/dri/card0` của simplefb, không có render node |
| Backlight | ✅ | PMIC backlight; menu Omarchy chỉnh được; `bl_power` tắt/mở |
| Screen off/wake | ✅ | Power tắt đèn, Home đánh thức; chạm đánh thức không kích hoạt |
| Touch | ✅ | Chạm hoạt động; **hiccup khi áp lực bộ nhớ** (tài liệu Orchard ghi rõ cho bản 1 GB) |
| Wi-Fi | ✅ | `brcmfmac` + NetworkManager; SSH qua Wi-Fi đã test |
| Bluetooth input | ✅ | Bàn phím/tai nghe BT; cần test lại với thiết bị của bạn |
| Bluetooth audio | ✅ | A2DP AAC đã test trên j71 |
| Loa | ✅ | CS42L81; có thể bị câm sau suspend cho đến khi reload tab |
| Micro | ✅ | 2 mic số; PipeWire cần UCM capture entry cho desktop |
| Pin | ✅ | BQ2754x: capacity/voltage/current/temp/cycle |
| Sạc | ✅ | Nhận sạc USB-C 1.5 A; **dưới tải nặng + nóng có thể vẫn xả pin** |
| Suspend/resume | ✅ | s2idle; Home đánh thức; **không phải low-power** (mất ~61% trong 14 h ngủ) |
| Rotation | ✅ | Gia tốc kế + script Omarchy xoay 4 hướng |
| Buttons | ✅ | Home đánh thức; volume; mute switch |
| Light sensor | ✅ | CT819; auto-brightness có thể dùng |
| USB serial | ✅ | `ttyACM` qua Lightning; `orchard exec` dùng được |
| USB network | ✅ | CDC NCM; iPad `172.16.42.1`, host `172.16.42.2/30` |
| Internal storage | ✅ | ANS `asp0n1`; đọc/ghi đã test |
| Camera | ❌ | Không có driver |
| USB host | ❌ | Không cắm được hub/Ethernet/USB camera |
| Video decode | ❌ (HEVC) | A7 là VXD H.264-generation; không có driver H.265 dùng được; H.264 chưa được xác nhận |
| Touch ID | – | Phần cứng không có |
| Cellular | – | Bản Wi-Fi |

### Ý nghĩa cho remote work

- **Không thể dùng camera cục bộ** → video call phải dùng điện thoại/máy khác,
  hoặc camera IP/remote; chỉ audio call là khả thi trên iPad.
- **Không có USB host** → không có Ethernet dây, hub, USB camera, USB storage;
  ngoại vi chỉ qua Bluetooth (bàn phím, chuột, tai nghe).
- **1 GB RAM + không GPU** → web app hiện đại (Slack/Teams/Meet/Google Docs)
  chạy local sẽ rất chậm hoặc OOM. Hướng đúng là **thin client**:
  SSH/tmux cho terminal, Waypipe/FreeRDP/VNC cho GUI, còn browser nặng chạy remote.
- **Màn hình 1536×2048 software render** → mỗi frame ~12 MB; cuộn web là phép thử
  nặng nhất. Giảm resolution sẽ là tối ưu lớn nhất nếu làm được ở tầng m1n1/display.

## 3. Bộ nhớ và phân vùng

```text
RAM:   932 MiB total
Swap:  /dev/zram0, 1.8 GiB, zstd (Omarchy mặc định)
Root:  /dev/asp0n1p2, ext4, 14 GB, ~3.1 GB used, ~11 GB free
Boot:  /dev/asp0n1p1, vfat, 1 GB, ~11 MB used
```

- zram được dùng làm swap; khi qs + Firefox cùng chạy, swap từng đầy 1.8 GB,
  `kswapd0` và nén zstd chiếm nhiều CPU, mọi process chuyển sang trạng thái `D`.
- Sau khi tắt `qs`, swap tụt từ **1863 MB → 574 MB**, RAM trống từ **22 MB → 330 MB**.
  Đây là bằng chứng mạnh nhất rằng shell Quickshell là overhead lớn, không phải
  "cần thêm RAM".
- Sau khi restart `qs` (không lock), qs còn ~17–25% CPU và ~180–290 MB RSS;
  Firefox vẫn có thể đốt 75–120% CPU khi cửa sổ hiển thị.

## 4. Hiệu năng thực đo (2026-12-04)

> Các số dưới đây là từ bản Omarchy A cài trên **internal storage** ngày
> 2026-12-04. Chúng không phải benchmark của boot host-backed `peng-pad` hiện
> tại; kết quả 2026-12-05 nằm trong
> [BENCHMARKS-20261205.md](BENCHMARKS-20261205.md).

### 4.1 Tải nền

| Tình huống | RAM used | Swap used | Load | Ghi chú |
|---|---:|---:|---:|---|
| qs + Firefox (baseline) | 890–910 MiB | 1.4–1.8 GiB | 6.45 | Thrash, `kswapd0` 13–18% CPU |
| Tắt qs | 585 MiB | 574 MB | — | RAM trống 330 MB, hết thrash |
| qs restart, không lock | 776 MiB | 758 MB | — | qs 17% CPU, 232 MB RSS |

### 4.2 CPU

- `qs` (Quickshell): ~17–25% CPU khi idle; **cảnh báo Qt ABI**:
  > Quickshell was built against Qt 6.12.0 but the system has updated to Qt 6.12.1
  > without rebuilding the package. This is likely to cause crashes...

  Đây là lỗi đóng gói của image Omarchy hiện tại, không phải cấu hình sai của máy.
- `firefox-bin`: **75–120% CPU** khi chỉ mở `about:blank` hoặc trang Reader tĩnh.
  Nguyên nhân là software WebRender trên Wayland, không phải trang web.
- `labwc`: ~3–5% CPU, ~75 MB RSS khi compositing; dùng pixman (software).
- `kswapd0`: 13–18% CPU khi swap thrash.

### 4.3 Kết luận hiệu năng

- Cài lại **cùng image Omarchy A** sẽ tái hiện đúng các vấn đề trên:
  Quickshell lệch Qt, Firefox software render, 1 GB RAM.
- Tài liệu Orchard cho j71 ghi rõ:
  - **GPU desktop: ❌**
  - Display: simple framebuffer 1536×2048
  - Touch: "short hiccups remain under memory pressure on the 1 GB board"
- Vì vậy "cài chuẩn theo hướng dẫn" **không** giải quyết được độ giật.
  Muốn dùng làm mini laptop, phải giảm overhead userland và/hoặc đẩy việc nặng
  sang máy remote; không có distro nào biến A7 thành máy có GPU.

## 5. Hệ thống đã cài và các thay đổi

### 5.1 Cài đặt

- Full-disk: xoá GPT/iPadOS, tạo `/boot` 1 GB vfat + `/` 14 GB ext4.
- Dùng Orchard `--ibss` (xem `BOOT-CHAIN.md`), release Omarchy A 0.4.8.
- Log cài đặt thành công:
  `logs/install-pty-20261204-065804.log` — 765.1 MB streamed, 100%,
  `✓ Omarchy A is ready`.
- SSH key: `~/.cache/orchard/private/ssh/id_ed25519`.
- USB network: host `enp101s0f3u1` `172.16.42.2/30`, iPad `usb0` `172.16.42.1`.
- NAT host: `nft add rule ip nat POSTROUTING ip saddr 172.16.42.0/30 oifname "wlp4s0" masquerade`;
  iPad DNS `1.1.1.1`, `8.8.8.8`; HTTPS hoạt động, ICMP ra ngoài bị chặn.

### 5.2 Reader profile (đã làm, chưa đầy đủ)

- `/home/tablet/reader-home/index.html`: dashboard đọc sách/tìm kiếm.
- `/home/tablet/.mozilla/firefox/reader.default/user.js`: homepage, software
  rendering, 1 content process, sepia, tắt animation.
- `profiles.ini` trỏ tới `reader.default`.
- Firefox đã chạy với profile này; Folio có sẵn.
- **Chưa cài** zathura/mupdf/font vì `sudo` hỏng.

### 5.3 Các thay đổi thử nghiệm cần biết

- `~/.config/labwc/autostart` đã thêm `export OMARCHY_START_LOCKED=0`
  trước khi source autostart hệ thống; backup:
  `~/.config/labwc/autostart.bak-<timestamp>`.
- Đã tạo `~/.config/omarchy/shell.json` (idle lock = 0) nhưng **đường dẫn này
  bị shell bỏ qua**; shell dùng `~/.config/omarchy-ipad/shell.json`.
- `~/.config/omarchy-ipad/shell.json` hiện vẫn `idle.lock = 300`.
- `qs` đã được restart thủ công; **phải giữ `OMARCHY_TOUCH_MODE=1`** (xem F22).
  Thiếu biến này, lock screen dùng ô password thay vì keypad PIN, và bàn phím
  ảo nằm dưới lớp khoá nên không nhập được.
- Không có package nào được cài thêm; không có thay đổi phân vùng sau cài đặt.

### 5.4 Mật khẩu / PIN

- `secrets/pin.txt`: `474601` — **PIN 6 số của màn hình khoá**. Installer đã
  dùng `--pin-file` (log `logs/install-pty-20261204-065804.log`), nên đây là
  PIN đúng. Nhập đủ 6 số, keypad tự submit; không cần Enter.
- `secrets/password.txt`: password tài khoản, dùng cho `sudo`/SSH. **Không**
  dùng để mở lock screen; lock chỉ nhận PIN qua `omarchy-lock-password`.
- Sai 5 lần → `pam_faillock` khoá 5 phút; đợi hết rồi thử lại một lần.
- Nếu màn hình khoá hiện ô password (không có keypad): đó là qs thiếu
  `OMARCHY_TOUCH_MODE=1`; dùng `scripts/ipad-session.sh restart-labwc` khi có
  SSH/USB, không kill qs đang khoá (F22).

## 6. Nguồn và bằng chứng

- Orchard device page j71: `docs/devices/j71.md` trong Orchard 0.3.22.
- Compatibility table: `docs/compatibility.md` — j71 "Installs ✅, GPU ❌".
- Routes: `routes.toml` — `ibss` fits `s5l8960x`, ends m1n1.
- Device: `devices/j71/device.toml`, `devices/j71/boot.json`.
- Kernel/DTB: `s5l8960x-j71.dtb`, platform `apple-4k`.
- Log cài đặt và boot: `logs/install-pty-20261204-065804.log`.
- Đo hiệu năng: các lần chạy SSH ngày 2026-12-04 (xem `TEST-PLAN.md`).
- IPSW: `iPad_64bit_12.5.8_16H88_Restore.ipsw` (SHA-256 ở trên).
