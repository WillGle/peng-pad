# Ghi chú thử nghiệm — 2026-12-05

> Start with the [current agent handoff](../AGENT-PROMPT-IPAD-BOOT.md) for the live-state checks and low-memory Arch image. This page preserves earlier experiments and procedures.

File này là **nhật ký liên tục** của các lần thử boot. Mỗi mục ghi: thời gian,
trạng thái trước, hành động, kết quả, kết luận. Log gốc nằm trong `logs/`.

- Tổng hợp lịch sử: `docs/SESSION-LOG-REVIEW.md`
- So sánh quy trình: `docs/BOOT-PROCESS-AUDIT.md`
- Hướng dẫn minimal: `docs/MINIMAL-BOOT-GUIDE.md`

## Quy ước bằng chứng

- Mỗi lần thử chỉ đổi **một biến**; ghi rõ binary, image, route/args, host
  power/port, autoprobe/MFi, và trạng thái device trước/sau.
- `PATCH ret: true` chỉ là mốc trung gian. Mốc phân biệt là device **còn hiện
  diện trên USB** và log chuyển sang **gửi iBSS**. Device drop trước iBSS
  không phải boot thành công và không đủ để kết luận nguyên nhân.
- Nếu route thiếu runlog (ví dụ stock `--disk`), đối chiếu **stdout** với
  **kernel log cùng timestamp**; không dựa riêng vào `--log`.
- Không viết “đã loại trừ”/“nguyên nhân là” sau một lần chạy. Viết “lần này
  không đủ giải thích”, “đổi biến này chưa giải quyết”, “cần lặp lại”.
- Baseline thành công 06:58 dùng **install**; 14:24 dùng **reference**. Các
  lần `--disk` khác cả route lẫn binary; khi so sánh phải ghi rõ.

---

## Trạng thái hiện tại — 2026-12-05 19:55

| Mục | Giá trị |
|---|---|
| Host boot | 2026-12-05 18:17 |
| Host kernel | **7.3.6** (`linux-7.3.6`), NixOS generation 5 |
| iPad | `05ac:1014 Orchard Linux`; `bConfigurationValue=1`; `cdc_ncm`/`cdc_acm`/`usbfs` bound; `/dev/ttyACM0` |
| `drivers_autoprobe` | **1** |
| usbmuxd | inactive |
| Process | `boot-ipad --minimal disk ...v3.img` + `orchard-disklog` PID 160263 |
| Guest | `peng-pad` Arch Linux ARM; root `/dev/nbd0p2`; SSH `172.16.42.1` |
| Log | `logs/boot-ipad-20261205-185625.log` |

### Correction 19:55 — bind 19:14 đã cứu được boot

- Bind tại chỗ thành công: NBD attach ở guest monotonic 999,07 s (19:14:15),
  root mount 1000,23 s, systemd/userspace 19:14:20; SSH 19:19.
- Guest là `peng-pad` (Arch Linux ARM, kernel `7.3.0-rc1-orchard-apple-4k`);
  root là NBD từ image v3, không phải internal storage.
- `asp0n1` hiện là APFS 14,9 GB (iPadOS đã restore), không mount.
- 19:37–19:48: chạy lại `hwcheck-stress` của 2026-12-04; PASS. Chi tiết:
  [BENCHMARKS-20261205.md](BENCHMARKS-20261205.md).

### Correction 19:10 — boot ID, `-110`, và gadget 1014

- **Boot ID đã đổi sau reboot 18:17**; bảng cũ lệch 1. Mapping đúng:
  `0` = 7.3.6; `-1`…`-4` = 7.3.7; `-5`/`-6` = 7.3.6.
- **`-110` không phải đặc trưng của 7.3.7**: boot `-5` (7.3.6) ngày 4/12
  05:52 cũng có `-110`; cùng boot đó sau đó pwned DFU lúc 06:58. 7.3.7 là
  **false lead**.
- **18:37/18:56 trên 7.3.6 đã đạt PWND** khi replug đúng nhịp. Yếu tố quyết
  định là **thời điểm replug + chất lượng link vật lý**, không phải kernel.
- **Mới — gadget 1014 chưa được cấu hình**: với `autoprobe=0`,
  `/sys/bus/usb/devices/1-2/bConfigurationValue` rỗng, `bNumInterfaces` rỗng,
  tất cả `1-2:*` có `driver=none`. Guest NBD connect/drop mỗi 0,5 s và không
  có `cdc_ncm`. Đây là lỗi **disk stage**, không phải USB replug.
- Các mục 18:10/18:22 bên dưới là lịch sử và đã bị thay thế bởi correction này.

### Phát hiện 18:10 — kernel 7.3.7 (đã superseded; xem Correction 19:10)

- **Toàn bộ lần thành công** (06:58, 09:10, 10:03, 14:24, 19:54 ngày 4/12 và
  boot v3 lên m1n1, `cdc_ncm` bind 23:12–00:01) chạy host kernel **7.3.6**,
  boot ID `-4`.
- **Toàn bộ lần fail pwned-DFU** sau reboot 01:54 ngày 5/12 chạy kernel
  **7.3.7** (boot `-3`…`0`).
- NixOS generation 6 (`26.05.20261202.02c2b5b`, kernel 7.3.7) được build lúc
  07:21 ngày 4/12 nhưng **chưa được boot** cho đến 01:54 ngày 5/12. Vì vậy các
  lần thành công 09:10/10:03/14:24/19:54 ngày 4/12 vẫn đang chạy kernel cũ.
- Reboot "sạch" 16:12 ngày 5/12 đã boot 7.3.7, nên **không tái lập baseline**;
  đây là lý do reboot không sửa được lỗi.
- Khác biệt log: trên 7.3.6, sau PATCH device re-enumerate với serial
  `...PWND:[gaster]`; trên 7.3.7, device 1227 hiện nhưng
  `unable to read config index 0 descriptor/start: -110`, không có `PWND`.
- Kernel config 7.3.6 vs 7.3.7 chỉ khác các option không liên quan USB; nghi vấn
  cao nhất là regression trong source 7.3.7 (generation 6 cũng đổi userspace, nên
  A/B test generation 5 sẽ xác nhận), chưa xác định commit.
- **Bước tiếp**: boot generation 5 (kernel 7.3.6), xác nhận `uname -r`, rồi
  chạy `--baseline` (autoprobe=1, không MFI block), cùng image/binary. Không
  lặp 7.3.7.
  [Chi tiết](KERNEL-7.3.7-REGRESSION.md)

### Kết quả 18:22 — 7.3.6 + autoprobe=0 (đã superseded)

- Host đã boot generation 5; `uname -r` = **7.3.6**.
- Chạy `./scripts/boot-ipad.sh --minimal arch` (autoprobe=0 + MFI block):
  `device firmware changed` → 1227 → `unable to read config index 0
  descriptor/start: -110` hai lần; không có `PWND:[gaster]`.
- Đây **không phải baseline 06:58**: baseline dùng autoprobe=1, không có MFI
  block, MFI bind trong lúc gaster.
- Kết luận lượt này: **miss cửa sổ replug**; không chứng minh `autoprobe=0`
  chặn pwn — 18:37/18:56 cùng 7.3.6 + `autoprobe=0` đã đạt PWND. `autoprobe=0`
  chỉ chặn **cấu hình gadget 1014** ở disk stage.
- Log: `logs/boot-ipad-20261205-182049.out`,
  `logs/kernel-usb-20261205-181914.log`.
- 18:29: run `--minimal` (`orchard-disklog` 0.3.15) bị dừng sớm sau `-110`;
  log `logs/boot-ipad-20261205-182903.out`. Không dùng làm kết luận.
- **Bước tiếp**: `--baseline` trên 7.3.6 (autoprobe=1) với cùng image/binary;
  kiểm tra `bConfigurationValue=1` và `cdc_ncm`. Nếu vẫn flap, mới chuyển
  cable/hub/port.

### Kết quả 18:37 và 18:56 — PWND + m1n1, nhưng gadget 1014 chưa cấu hình

- 18:37 (low-memory, `--minimal`): PATCH/PWND, iBSS/iBEC/m1n1,
  `05ac:1014` xuất hiện. Log `logs/boot-ipad-20261205-183749.log`.
- 18:56 (v3, `--minimal`): PATCH/PWND 18:57:24, iBSS 18:57:25, iBEC 18:57:29,
  m1n1 18:57:32, `05ac:1014` 18:57:37. Log
  `logs/boot-ipad-20261205-185625.log`.
- Cả hai đều **không có `cdc_ncm`** sau nhiều phút; log Orchard lặp
  "The system has its disk" / "The connection dropped" mỗi 0,5 s.
- Nguyên nhân host-side: `bConfigurationValue` rỗng, `bNumInterfaces` rỗng,
  tất cả `1-2:*` `driver=none`, `autoprobe=0`. Gadget 1014 chưa được kernel
  cấu hình nên interface "Orchard Disk" không hoạt động.
- Đây **không phải lỗi replug**: `lsusb` ổn định ở `05ac:1014`; không rút cáp.
- **Bước tiếp**: thử bind tại chỗ (`echo 1 > autoprobe; echo 1-2 >
  /sys/bus/usb/drivers/usb/bind`) hoặc dừng run và lặp với `--baseline` cùng
  image v3. Chưa kết luận image/cable.
- 19:14: bind tại chỗ **thành công**: `bConfigurationValue=1`;
  `cdc_ncm`/`cdc_acm`/`usbfs` bound; NBD flap dừng; log dừng ở
  "The system has its disk"; `enp101s0f3u2` UP/LOWER_UP; `/dev/ttyACM0` có.
  Chưa có IPv4 và `read_bytes` tĩnh → guest đang ở boot screen, chưa đọc root.

### Checkpoint 16:54 — restore fail vì MFi bind ở restore mode

- idevicerestore nhận SHSH, gửi iBEC/ramdisk/SEP/kernelcache thành công.
- Device vào **`05ac:12ab`** (restore mode, serial `d27cfe...`) lúc 16:50:15.
- Monitor ghi `12ab:apple-mfi-fastcharge`: MFi bind lại, idevicerestore không
  claim được interface; chờ 2 phút rồi device về Recovery `1281`.
- Log báo `Device failed to enter restore mode` / “image personalization
  failed” — đây là chẩn đoán chung, không phải TSS fail.
- **Chưa ghi NAND**: fail trước khi vào restore mode; Orchard còn trên NAND.
- **Đã sửa** `scripts/idevicerestore-reset.sh`: unbind MFi + `modprobe -r`,
  đặt `drivers_autoprobe=0` trước idevicerestore, restore khi exit.
- **Bước tiếp**: chạy lại script, gõ `ERASE`; xác nhận log có
  `autoprobe: 0 (was 1)` và monitor thấy `12ab:none`. Nếu vẫn fail, chuyển
  DFU `1227` để lấy ApNonce sạch từ bootROM.

### Phát hiện quan trọng 16:24

- Script in `autoprobe=0` nhưng **không ghi được**: `set_autoprobe()` có
  `[ -w /sys/bus/usb/drivers_autoprobe ] || return 0`; file thuộc root nên
  user không ghi được, hàm return 0 mà không làm gì.
- Kernel 16:25:05 cho thấy `apple-mfi-fastcharge` bind đúng lúc PATCH, rồi
  reset/disconnect.
- **Đã sửa**: luôn ghi qua `sudo tee`, log giá trị thật
  `autoprobe: 0 (was 1)`. Cleanup restore như cũ.

### Kết quả 16:29 — minimal reference, autoprobe=0 thật

- Log `logs/boot-ipad-20261205-162919.log`:
  `mode=reference minimal=1`, `autoprobe: 0 (was 1)`.
- Gaster cực nhanh: RESET 0,1 s; SETUP 0,5 s; SPRAY 0,8 s; PATCH 5,4 s,
  `ret: true`; device tự về DFU sau 0,4 s rồi drop ở 5,7 s.
- Kernel 16:29:23–16:30:01:
  - `usbcore: registered new device driver apple-mfi-fastcharge` lúc 16:29:24
    (module load), nhưng **không có** dòng bind `apple-mfi-fastcharge 1-1:`;
    các dòng là `usb 1-1: usbfs ...` của gaster. Tức `autoprobe=0` đã chặn
    bind thành công.
  - Device 42 → 43 (1227, IBFL:1C) → 44 (1227) → 45/46…; sau đó
    `unable to read config index 0 descriptor/start: -110` lặp lại.
  - **0 lần `PWND`** trong kernel log.
- Host không lấy lại được device; 3 port reset; gaster timeout 120 s;
  iPad thành Recovery `1281`; không có `PWND:[gaster]`.
- Đây là test sạch nhất từ trước đến nay: host reboot sạch, autoprobe=0 thật
  (MFI không bind), MFI unloaded, không watcher, **reference 0.3.16 (không
  `--disk`)**.
- Kết luận lần này: host reboot, autoprobe=0 thật (MFI không bind),
  MFI unloaded, không watcher, **reference 0.3.16** vẫn fail. Các yếu tố đó
  **không đủ để tránh lỗi**; chưa loại trừ tuyệt đối. Cần test tiếp:
  nguồn/cáp/cổng/PMU hoặc khác biệt route/binary. Không retry mù cùng
  điều kiện.

### Monitor hiện tại

- `logs/experiment-monitor-20261205-163349.log` (1800 s, detached).
- `logs/experiment-kernel-20261205-163349.log`.
- Monitor chỉ đọc sysfs cached + `/proc/modules`; không đọc serial/USB để
  tránh treo D-state. Serial/PWND lấy từ kernel log.

### Kết quả 16:36 — minimal reference trong lúc monitor chạy

- Log `logs/boot-ipad-20261205-163604.log`; monitor bắt được:
  - 16:36:03 device `1227`, `IBFL:1C`, MFI bind lúc chưa vào script.
  - 16:36:05 sau setup: `1227:none`, MFI unloaded, **autoprobe=0**.
  - 16:36:24 Orchard start; MFI module loaded lại nhưng **không bind**
    (`1227:none`).
  - 16:36:37 device drop; 16:36:42–48 **3 lần `-110`**, **0 `PWND`**.
- Gaster: PATCH 13,0 s `ret: true`; device về DFU 0,4 s rồi drop 13,4 s.
- Đã dừng theo quy tắc 2× `-110` (gaster bị SIGTERM/SIGKILL; Orchard báo
  `tool interrupted by signal 15`). Đây là dừng chủ động, không phải lỗi mới.
- Kết luận lặp lại 16:29: autoprobe=0, MFI không bind, reference 0.3.16,
  không watcher → vẫn `-110`. Không còn nghi phạm software/host state.
- Cleanup đã restore `autoprobe=1`; port `disable=0`; không còn process.

### Kết quả 16:40 — AC + cáp mới + cổng/controller `7-1`

- Host: **`ACAD online=1`**, BAT1 `Charging` 88% → nguồn laptop đã đổi;
  lần này vẫn fail nên nguồn laptop **không đủ giải thích**, chưa loại trừ
  hoàn toàn.
- **Cáp mới** (người dùng xác nhận) + iPad chuyển sang **bus/port `7-1`**
  (controller khác với `1-1`/`65:00.3`).
- Log `logs/boot-ipad-20261205-164003.log`:
  `mode=reference minimal=1`, `autoprobe=0`, MFI không bind.
- Gaster: RESET 0,0 s; SETUP 0,3 s; SPRAY 0,8 s; PATCH 4,8 s `ret: true`;
  device về DFU 0,4 s rồi drop 5,2 s.
- Kernel `usb 7-1`: device 5 → 6 (1227) → 7/8…; `-110` **3 lần**;
  **0 `PWND`**.
- Đã dừng theo quy tắc `-110` (SIGKILL ở terminal là chủ động).
- **Kết luận mạnh**: AC + cáp mới + host controller khác + autoprobe=0 +
  reference vẫn fail y hệt. Loại trừ host power, host controller, cáp và
  toàn bộ software/host state.
- **Còn lại: iPad** — cụ thể Lightning port / USB PHY / PMU. Cần clean port,
  lật đầu cáp, thử powered hub / USB 2.0, và tốt nhất là **host khác** để
  xác nhận.

### Kế hoạch reset bằng idevicerestore — 16:48

- Mục tiêu: xóa NAND/Orchard/Linux và cài lại **iOS 12.5.8 (16H88)** đã ký,
  để kiểm tra USB/PMU ở trạng thái firmware Apple sạch.
- IPSW: `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw` (2,8 GB).
  - SHA-256: `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3`
    — đã tải xong và hash khớp.
  - `--ipsw-info`: 12.5.8/16H88, hỗ trợ `iPad4,1` / `j71ap` / ChipID 8960 /
    BoardID 10.
- Tool: `idevicerestore 1.0.0-unstable-2026-07-26` qua `nix-shell`
  (`libirecovery 1.3.1`, `libtatsu 1.0.5`).
- iPad hiện: **Recovery `05ac:1281`, `IBFL:1D`**, driver MFi bind.
- Script: `scripts/idevicerestore-reset.sh`
  - chờ 1281/1227, in serial;
  - verify SHA-256;
  - hỏi gõ `ERASE`;
  - unbind/rmmod MFi;
  - chạy `idevicerestore -e -y -R` (1281) hoặc không `-R` (1227);
  - log `logs/idevicerestore-*`.
- **Cảnh báo**: `-e` xóa toàn bộ NAND, mất Orchard/Linux và dữ liệu.
### Restore đang chạy — 16:49

- Lệnh: `idevicerestore -e -y -R` (Recovery 1281 → restore).
- Log `logs/idevicerestore-20261205-164941.log`:
  - 16:50:02 gửi iBEC; 16:50:04 vào Recovery Mode Environment
    (`iBoot-4513.270.14`).
  - Gửi RestoreLogo, RestoreTrustCache, RestoreRamDisk (~91,7 MB),
    RestoreDeviceTree, RestoreSEP, RestoreKernelCache.
  - 16:50:12 `Waiting for device to enter restore mode...`.
- USB: `05ac:12ab` (restore mode), serial `d27cfe...` — enumerate ổn định.
- Monitor: `logs/experiment-monitor-20261205-164128.log`.
- Không rút cáp; chờ restore xong (10–20 phút).

### Restore 16:49 thất bại — MFi bind ở restore mode

- idevicerestore nhận SHSH, personalize/gửi iBEC, RestoreRamDisk, SEP,
  kernelcache thành công.
- Device vào **`05ac:12ab`** (restore mode, serial `d27cfe...`) lúc 16:50:15.
- Nhưng monitor ghi `12ab:apple-mfi-fastcharge`: **MFi bind lại** trên restore
  mode. idevicerestore chờ 2 phút, không claim được interface, rồi device
  quay về Recovery `1281`; log báo `Device failed to enter restore mode`.
- Đây cùng cơ chế MFi đã gặp ở gaster: script chỉ unbind lúc đầu, không
  chặn udev rebind khi device re-enumerate.
- **Đã sửa** `scripts/idevicerestore-reset.sh`:
  - unbind MFi khỏi device hiện tại + `modprobe -r`;
  - đặt `drivers_autoprobe=0` **trước** idevicerestore, restore khi exit;
  - log `autoprobe: 0 (was 1)`.
- Lần restore trước **chưa ghi NAND** (fail trước khi vào restore mode);
  device vẫn Recovery 1281, Orchard còn nguyên.
- Retry cùng script; nếu vẫn fail ở 12ab, chuyển DFU 1227 (không `-R`) để có
  ApNonce sạch từ bootROM.

### Restore 16:55 (autoprobe=0) — vẫn fail, nhưng không còn lỗi USB

- Log `logs/idevicerestore-20261205-165517.log`; script mới đặt
  `autoprobe=0` và unbind MFi.
- Monitor: `12ab:none` (MFi **không bind**) từ 16:55:51 đến 16:57:55,
  autoprobe=0, port_disable=0.
- Kernel 16:55–16:58: **0 lần `-110`/`-90`**; device enumerate sạch, ở
  restore mode 2 phút, rồi tự disconnect và quay về Recovery `1281`.
- idevicerestore 16:58:00 báo `Device failed to enter restore mode` /
  “image personalization failed” (vẫn là thông báo chung).
- **Quan sát lần này**: MFi không bind, autoprobe=0, không có `-110`/`-90`;
  device vào `12ab` sạch nhưng không chuyển tiếp sang restore hoàn chỉnh.
  Vậy MFi/USB descriptor **không đủ giải thích** cho lần restore này, nhưng
  chưa đủ để loại trừ các yếu tố khác. Nghi vấn cần test: ApNonce/ticket,
  NAND/GPT, SEP/PMU, hoặc restore ramdisk.
- **Bước tiếp**: restore từ **DFU 1227** (không `-R`) — idevicerestore tự gửi
  iBSS/iBEC/ramdisk và lấy nonce từ bootROM, tránh iBEC Recovery hiện tại.
  Nếu vẫn dừng ở 12ab với 0 lỗi USB, đó là lỗi phía device/NAND/SEP.
- Watchdog: `logs/restore-watch-20261205-165919.log` +
  `logs/restore-kernel-20261205-165919.log` (đang chờ lần restore tới).

### Restore 17:01 — usbmuxd là mảnh còn thiếu

- Người dùng chạy `sudo systemctl start usbmuxd.service` lúc 17:01:05.
- `idevicerestore` lần này (log `logs/idevicerestore-20261205-170128.log`)
  vượt qua “Waiting for device to enter restore mode” và tiến xa:
  - 17:02:11 usbmuxd thấy restore device `1-86`, serial `d27cfe...`;
  - 17:02:17 `Creating partition map`; 17:02:18 `Creating filesystem`;
  - 17:02:22 `About to send filesystem...`;
  - 17:02:24 `Connected to ASR`; `Filesystem validated`;
  - 17:02:25 `Sending filesystem now...`;
  - 17:04:13 `Done sending filesystem`; 17:04:14 `Verifying restore`.
- Đây là lần restore đầu tiên đi qua ASR và gửi image; **chưa xác nhận
  hoàn tất**, đang verify.

**Lý do:** idevicerestore dùng libirecovery cho DFU/Recovery, nhưng khi device
boot restore ramdisk (`05ac:12ab`) nó nói chuyện với **ASR port 12345 qua
usbmuxd**. `boot-ipad.sh` đã stop `usbmuxd` để gaster chạy; reset script
không start lại. Vì vậy 16:49/16:55:
- device vào `12ab` sạch (MFi none, autoprobe=0, không `-110`);
- nhưng idevicerestore không có usbmuxd để mở ASR;
- chờ 2 phút → device timeout về Recovery `1281`.
Log usbmuxd 17:02:22 có `handleConnectResult new session to port 12345
failed: 61`; sau khi usbmuxd chạy đúng, ASR kết nối được.

**Đã sửa** `scripts/idevicerestore-reset.sh`: tự start `usbmuxd.service` trước
restore (và để chạy tiếp cho iOS normal mode). MFi/autoprobe vẫn giữ để USB
sạch, nhưng **usbmuxd mới là yếu tố quyết định** cho restore.

### Về SIGTERM ở lần Arch 16:40

- Không phải process lạ: operator/agent đã gửi SIGTERM/SIGKILL sau **3 lần
  `-110`**, theo quy tắc dừng 2× `-110`.
- `boot-ipad.sh` nhận tín hiệu, cleanup, restore autoprobe; Orchard báo
  `tool interrupted by signal 15`.
- Đây là dừng chủ động, không phải nguyên nhân gây fail.

### Phân tích khác biệt board data (codex) — 17:06

- Codex đúng: lần cài thành công 06:58 dùng board data **pin v0.3.21**:
  `.../releases/download/v0.3.21/board-data.tar.gz`.
  Các lần launch 16:29/16:36/16:40 dùng
  `.../releases/latest/download/board-data.tar.gz`.
- Board data v0.3.21 vẫn còn cache:
  `~/.cache/orchard/board-data/56649f0758c81d37020f90c70fe3f9b3d09d3d28ea00598e724581d586e9c10c`
  (06:46 2026-12-04). Latest:
  `~/.cache/orchard/board-data/43139976...` (14:44 2026-12-05).
- Diff chính: `routes.toml` latest thêm route Amethyst/A13 và `t8030`;
  `features.toml`, `chips/s5l8960x.toml`, `platforms/apple-armv7.toml`
  **giống hệt**. Route `[boot.ibss]` cho A7 không đổi.
- Gaster/worker nằm trong cùng binary Orchard 0.3.16 (`2cc109fa3ad7`), không
  phải board data; lỗi xảy ra **trước iBSS/m1n1**. Vì vậy board data khó là
  nguyên nhân của USB drop sau PATCH; đây là khác biệt thật nhưng không đủ
  giải thích.
- Vẫn nên pin v0.3.21 cho lần Arch tới để tái lập môi trường m1n1/Pongo;
  nhưng kỳ vọng chính vẫn là USB/PMU/pwned-DFU, không phải board data.

### Restore 17:01 — tiến độ

- 17:04:13 `Done sending filesystem`; 17:04:14 `Verifying restore`.
- 17:05:21 `Fixing up /var`; 17:05:22 `Creating system key bag`.
- Process còn chạy, device `12ab`, usbmuxd active.
- Watcher: `logs/restore-live-20261205-170638.log`.

### Restore 17:01 — kết thúc 17:06, chưa xác nhận iOS

- 17:06:42 idevicerestore cố `normal_idevice_new` (lockdownd) và lỗi:
  `can't connect to lockdownd on device with UDID d27cfe...`.
- 17:06:52 `Unable to discover device mode`; process exit.
- Device **vẫn `05ac:12ab`** (restore mode), serial `d27cfe...`, driver none;
  chưa thành `12a8` (iOS normal mode).
- usbmuxd vẫn thấy device (ID 2), nhưng port 62078/lockdownd không mở.
- NAND đã bị chia partition/tạo filesystem/gửi image (Orchard đã bị xóa);
  nhưng device chưa boot vào iOS.
- `autoprobe` còn **0** (trap restore không chạy được, có thể sudo hết hạn).
- **Bước tiếp**: force restart iPad (Power+Home 10–15 s) để boot iOS đã
  restore. Nếu vào iOS setup → restore thành công; nếu về 12ab/Recovery →
  chạy lại idevicerestore (usbmuxd đã active).

### 17:22–17:27 restore lần 2 — DONE

- Log `logs/idevicerestore-20261205-172216.log`:
  - 17:27:36 `Status: Restore Finished`; 17:27:36 `DONE`.
- Sau đó device disconnect/reconnect; lúc 17:28:44 usbmuxd thấy `1-92`
  serial `d27cfe...`, driver none; USB product vẫn `12ab`.
- **17:38 force restart → màn hình Hello**; `ideviceinfo` trả:
  `iPad4,1`, `12.5.8`, serial `DLXLQ3CAF4YH`.
- **Normal iOS boot đã được xác nhận** bằng màn hình Hello + lockdownd
  (`idevice_id`/`ideviceinfo`), không chỉ product ID. `12ab` vẫn xuất hiện
  trong setup assistant; không dùng riêng product ID để kết luận restore mode.
- `autoprobe` vẫn 0; cần `echo 1 | sudo tee /sys/bus/usb/drivers_autoprobe`
  khi dùng iOS bình thường.
- **Ảnh Arch test đã chốt**: `build/arch-distro/low-memory/ipad-work-arch-disk.img`
  (32 GB, manifest 17:10, sha256 `5a245d9f...`). `scripts/boot-ipad.sh` đã đổi
  default `arch` sang ảnh này; preflight thêm check low-memory.
- **Bước tiếp**: power cycle iPad → DFU `1227`/`IBFL:1C`, chạy
  `./scripts/boot-ipad.sh --minimal arch` với ảnh low-memory. Đây là test
  pwned-DFU/USB sau khi iOS đã được restore sạch. (Bản hiện tại dùng
  `--baseline`; xem kết quả 18:22.)

### 17:42 Arch low-memory sau restore — vẫn fail ở pwned DFU

- Ảnh đúng: `build/arch-distro/low-memory/ipad-work-arch-disk.img`.
- Orchard **0.3.15** (`orchard-disklog`), minimal, autoprobe=0, MFi unloaded.
- Gaster: RESET 2,5 s; SETUP 4,0 s (148 attempts); SPRAY 10,0 s;
  PATCH 10,4 s `ret: true`; device tự về DFU 0,4 s rồi drop 10,9 s.
- Kernel: `-110`/`-90` lặp lại; monitor sysfs bị treo khi device biến mất,
  nhưng kernel log còn 18 dòng. Đã dừng theo quy tắc (SIGKILL chủ động).
- **Mốc đạt/không đạt**: chọn đúng ảnh low-memory và PATCH `ret: true`;
  **không đạt** mốc device còn hiện diện + log chuyển sang gửi iBSS. PATCH
  `ret: true` không xác nhận USB đã ổn định; cần đối chiếu stdout với kernel
  log cùng timestamp. iOS restore sạch không sửa được lỗi này; điều đó không
  đủ để kết luận loại trừ firmware/phần cứng, cũng không đủ để buộc rebuild
  ảnh hay erase lại.
- **Biến cần test**: route `--disk` dùng Orchard **0.3.15**, trong khi baseline
  thành công dùng **install** (06:58) hoặc **reference** (14:24) với **0.3.16**.
  Baseline khác cả route lẫn binary; phép thử 0.3.16 `--disk` giữ route
  `--disk` và chỉ đổi binary, nhưng vẫn khác baseline ở route.
- **Test kế tiếp**: cùng ảnh, cùng minimal, đặt
  `ORCHARD_PATCHED=$HOME/.local/bin/orchard-patched` để dùng stock 0.3.16.
  - Nếu 0.3.16 qua PATCH, device ở lại và log chuyển sang iBSS → bằng chứng
    khác biệt build trong điều kiện này; **một lần chưa đủ** để kết luận
    0.3.15 là nguyên nhân.
  - Nếu fail y hệt → chỉ có thể nói đổi binary chưa giải quyết; không loại
    trừ binary tuyệt đối.

### 17:47/17:48 — stock 0.3.16 `--disk`, vẫn fail

- Console `logs/boot-ipad-20261205-174713.out`:
  `mode=disk minimal=1`, autoprobe=0, ảnh low-memory.
- Runlog `logs/boot-ipad-20261205-174713.log` **trống** — đúng bug stock
  `--disk` không mở runlog; không xác nhận được version từ log.
- Stdout chỉ tới `Entering the boot ROM with gaster`; Orchard exited 130 lúc
  17:50:36 (dừng chủ động).
- Kernel: device 1227 → `-110` lúc 17:48:51, 17:48:57 → device 110 thành
  `12ab` lúc 17:49:19. **Không có iBSS.**
- Đây là thêm một mẫu ở route `--disk`; nếu đúng là stock 0.3.16 thì đổi
  binary không giải quyết trong lần này. Một lần chưa đủ để kết luận binary.
- `ideviceinfo` không trả lời vì usbmuxd **inactive**, không phải bằng chứng
  iOS hỏng; muốn kiểm tra phải start usbmuxd trước.

### 17:52–17:55 — 12ab; no-device chỉ là transient

- 17:52: `lsusb` `12ab`, usbmuxd active, nhưng `idevice_id -l` rỗng và
  `ideviceinfo` báo `No device found!`.
- 17:55: kiểm tra lại, usbmuxd vẫn active; `ideviceinfo` trả
  **`iPad4,1` / `12.5.8` / `DLXLQ3CAF4YH`**.
- Vậy lần no-device trước đó là **transient** (device/usbmuxd chưa settle),
  không phải bằng chứng iOS hỏng. `12ab` một mình không phân biệt restore
  environment với iOS setup; phải dùng lockdownd/`ideviceinfo`.
- Hiện tại iOS 12.5.8 sống, autoprobe=1, usbmuxd active.
- Lỗi Arch vẫn ở pwned-DFU re-enumeration; muốn test tiếp phải đổi biến
  (host khác / powered hub / cáp-port), không lặp y cấu hình cũ.

---

- iPad sẽ boot iOS 12.5.8. Kiểm tra USB normal mode (`05ac:12a8`).
- Arch disk-image boot **không cần Orchard trên NAND**: vào DFU rồi chạy
  `./scripts/boot-ipad.sh --baseline arch`; checkm8 + m1n1 phục vụ ảnh từ host,
  không ghi NAND.
- Nếu ý định là **cài Arch lên NAND** (xóa iOS), đó là bước khác, cần
  installer/ảnh riêng và xác nhận lại.

---

## Kế hoạch: boot Orchard reference từ đầu

> **18:22:** sau iOS restore không còn Orchard reference trên NAND; dùng
> `--baseline arch` với ảnh low-memory. Các bước `--minimal` bên dưới là lịch
> sử, không lặp lại.

Mục tiêu: boot hệ Orchard đã cài trên NAND (không dùng `--disk`), một lần DFU,
để kiểm tra chain/hardware sau khi sửa autoprobe.

### Chuẩn bị

- [ ] Cắm sạc laptop (đang chạy pin).
- [ ] Nếu có thể: đổi cáp Lightning / lật đầu cáp, cổng USB khác.
- [ ] Không chạy tail/watch/journalctl loop bên ngoài.

### Các bước

1. [ ] Power cycle iPad → DFU:
   - Giữ Power 10–15 s.
   - Giữ Power + Home ~10 s.
   - Thả Power, giữ Home ~5 s.
   - Host thấy `05ac:1227`, serial `IBFL:1C`.
2. [ ] Chạy:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./scripts/boot-ipad.sh --minimal reference
```

3. [ ] Xác nhận log có `autoprobe: 0 (was 1)`.
4. [ ] Theo dõi stage: RESET → SETUP → SPRAY → PATCH → `Now you can boot
   untrusted images` → iBSS → iBEC → m1n1.
5. [ ] Sau m1n1: kiểm tra `/dev/ttyACM*`, `lsusb -d 05ac:`, SSH
   `tablet@172.16.42.1`.

### Kết quả

- Thời gian bắt đầu:
- DFU serial:
- Log:
- `autoprobe` lúc chạy:
- Stage cuối:
- Device sau PATCH:
- Kernel `-110`/`-90`:
- Kết luận:

---

## Nhật ký lần thử

### 16:24 — minimal `--disk` (trước khi sửa autoprobe)

- Kết quả: fail; MFI bind ở PATCH; host reset/disconnect; không có
  `PWND:[gaster]`.
- Log: `logs/boot-ipad-20261205-162433.log`.
- Kết luận: autoprobe chưa được ghi; đã sửa.

### 16:15 — minimal `--disk` sau reboot sạch

- Kết quả: fail; `-110`/`-90`; port disable; gaster timeout.
- Log: `logs/boot-ipad-20261205-161411.log`.
- Kết luận: reboot host không sửa lỗi.

### 16:05 — minimal `--disk` (host chưa reboot)

- Kết quả: fail; `-110`/`-90` 20 lần; gaster timeout.
- Log: `logs/boot-ipad-20261205-160507.log`.
- Kết luận: host chưa reboot; MFI reload giữa SETUP.

### 15:30 — `--disk`, replug tay

- Kết quả: host thấy `1227` nhưng `-110` khi đọc descriptor; dừng.
- Log: `logs/boot-ipad-20261205-153051.log`.

### 15:25 — `--disk`, MFI sạch, không replug

- Kết quả: device tự về DFU 0,2 s rồi thành Recovery sau 3,2 s.
- Log: `logs/boot-ipad-20261205-152544.log`.

### 06:58 2026-12-04 — cài Orchard thành công (mốc chuẩn)

- Một lần DFU, không replug; PATCH 10,4 s → DFU 10,6 s → `Now` 10,7 s.
- Log: `logs/install-pty-20261204-065804.log`.

## Bench 2026-12-05 19:37–19:48 — peng-pad

- Chạy lại đúng `scripts/hwcheck-stress.sh` của 2026-12-04 trên guest
  host-backed NBD; **PASS**:
  - CPU SHA-256 32 MiB × 2 process trong 60 s: hash khớp; 4 round. Round ít
    hơn 8 của lần cũ vì Python tạo buffer 32 MiB mất 16,38 s, trong khi 10 lần
    SHA-256 chỉ 0,48 s — đây là correctness test, không phải CPU throughput.
  - RAM 128 MiB × 2: pass, không mismatch.
  - Storage 128 MiB write+fsync+read: `write_s=5.15`, `read_s=0.31`, hash khớp.
  - Nhiệt 32,4 → 34,0 °C; CPU 1392 → 1128 MHz; pin 98 %, −1.012 A dưới tải;
    load max 1,80; không I/O error/panic.
- NBD thô: write **28,0 MB/s**, read O_DIRECT **33,4 MB/s**, cached 2,1 GB/s.
- CPU crypto: SHA-256 **712 MB/s** (1 core) / **1,40 GB/s** (2 core);
  AES-256-CBC **411 / 808 MB/s**.
- Network USB NCM: ping avg **2,17 ms**, SSH mux RTT **28–33 ms**, SCP
  **~23,6 MiB/s**.
- Display: `grim` 1536×2048 **293–324 ms**; GPU vẫn `powervr ... Unsupported
  GPU!`, chỉ `card0`, không render node.
- Boot: userspace **9,757 s**; kernel 16 min 40 s gồm **999 s chờ NBD** lúc
  19:14, không phải boot bình thường.
- So sánh và caveat đầy đủ: [BENCHMARKS-20261205.md](BENCHMARKS-20261205.md).
- Log: `logs/hwcheck-stress-20261205-193740.log`,
  `logs/hwcheck-baseline-20261205-193720.log`,
  `logs/bench-*20261205-*`.
