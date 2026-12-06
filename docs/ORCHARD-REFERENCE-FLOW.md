# Orchard reference boot — flow đầy đủ + log các lần thử

Cập nhật: 2026-12-05 15:10. Thiết bị: iPad Air 1 (`j71`), ECID
`000005b42bbeff90`, serial `DLXLQ3CAF4YH`, CPID `8960`, BDID `10`.

Mục đích của tài liệu này: ghi lại **flow Orchard chuẩn** đã từng boot thành
công, và **toàn bộ diễn biến các lần thử ngày 2026-12-05**, để không phải suy
đoán lại từ đầu. Đây là boot reference, **không ghi NAND**.

> **Mục tiêu cuối là Arch-based distro.** Boot Arch từ ảnh disk trên host bằng
> `./scripts/boot-ipad.sh arch` (không ghi NAND). Orchard reference chỉ là
> bước kiểm chứng/đối chiếu flow; có thể bỏ qua và boot Arch trực tiếp.
> Việc thay Orchard trên bộ nhớ trong bằng Arch là giai đoạn riêng, cần xác
> nhận trước vì có ghi NAND.
>
> Bản đọc lại toàn bộ log từ đầu phiên:
> [`SESSION-LOG-REVIEW.md`](SESSION-LOG-REVIEW.md).

---

## 1. Trạng thái hiện tại

```text
2026-12-05T15:09:50+07:00
Bus 001 Device 044: ID 05ac:1227 Apple, Inc. Mobile Device (DFU Mode)
CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:10 ECID:000005B42BBEFF90
IBFL:1C SRTG:[iBoot-1704.10]
```

- iPad đang **DFU `1227`**, `IBFL:1C`; sẵn sàng cho một lần chạy script.
- Không còn launcher/gaster.
- Cổng USB 1 đang enabled (`disable=0`).
- Rule 70 có trong `/run/udev/rules.d`; `usbmuxd` inactive.
- `apple_mfi_fastcharge` vẫn loaded/bound; `scripts/boot-ipad.sh` sẽ
  block auto-load và unload/unbind trước khi gaster chạy.
- Chưa có thay đổi NAND nào trong các lần thử reference.

---

## 2. Flow Orchard chuẩn đã boot thành công

Nguồn: `logs/orchard-reference-success-20261204-142429.log` (trích từ
`logs/launch-ibss.log`, run 2026-12-04 14:24:29, Orchard 0.3.16
`2cc109fa3ad7`). Đây là log đầy đủ từ DFU đến lúc chuyển sang hệ đã cài.

### 2.0 Lần cài Omarchy đầu tiên — 2026-12-04 06:58

Đây là lần “chạy được Orchard” ở đầu session. Wrapper là
`scripts/ibss-install-pty.sh` (và bản không PTY `ibss-install-only.sh`).
Điểm quan trọng: **ngay sau khi DFU lên, wrapper unload MFi trước khi gọi
Orchard**:

```sh
timeout 10 pkexec sh -c '
  rmmod apple_mfi_fastcharge 2>/dev/null || true
  udevadm control --reload 2>/dev/null || true
  udevadm trigger --subsystem-match=usb 2>/dev/null || true
'
sleep 1
orchard install ... --ibss ...
```

Log chạy thật `logs/install-pty-20261204-065804.log`:

```text
[001.9] [orchard] Starting gaster, limit 120 s
[001.9] [orchard] USB now: Dfu at 1-1
[010.1] [gaster] Stage: PATCH
[010.4] [gaster] ret: true
[010.6] [orchard] USB now: Dfu at 1-1
[010.7] [gaster] Now you can boot untrusted images.
[010.8] [orchard] USB port reset: not needed, the device came back by itself after 0.2 s
[011.2] [orchard] ibss: Sending the patched iBSS
[012.5] [orchard] ibss: Sending the patched iBEC
[015.6] [orchard] ibss: Starting m1n1
```

Đối chiếu với lần 14:50 hôm nay (không unload MFi):

```text
[008.2] [gaster] Stage: PATCH
[008.2] [gaster] ret: true
[008.6] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s
[020.6] [orchard] USB port reset 1 ...
[026.7] [orchard] USB now: Recovery at 1-1
```

Cùng gaster, cùng cổng, cùng version Orchard. Khác biệt host-side lớn nhất là
**MFI driver đã được unload ở lần cài đầu, và chưa được unload ở các lần
launch sau**.

### 2.1 Log launch thành công đầy đủ — 2026-12-04 14:24

```text
[000.0] [orchard] Run log, 2026-12-04 14:24:29, orchard 0.3.16 (2cc109fa3ad7), linux x86_64
[000.0] [orchard] board data: https://github.com/OrchardLinux/orchard/releases/latest/download/board-data.tar.gz
[000.0] [shown] Orchard
[000.0] [orchard] fetch tools: checkra1n from https://assets.checkra.in/downloads/preview/0.1337.3
[000.0] [shown] ✓ iPad Air (Wi-Fi) in DFU mode
[000.0] [orchard] 07:24:29.339 ibss: Preparing m1n1
[000.0] [orchard] 07:24:29.352 ibss: Preparing the patched iBoot
[000.1] [orchard] 07:24:29.383 ibss: Entering the boot ROM with gaster
[000.1] [orchard] busy CPU: gaster on core 15, 15 cores kept busy until it ends
[000.1] [orchard] USB now: Dfu at 1-1
[000.1] [orchard] Starting gaster, limit 120 s
[000.1] [gaster] Timing: requests 5 ms, abort after 0 to 0 ms
[000.1] [gaster] [libusb] Waiting for the USB handle with VID: 0x5AC, PID: 0x1227
[000.1] [gaster] CPID: 0x8960
[000.1] [gaster] Found the USB handle.
[000.1] [gaster] Stage: RESET
[000.1] [gaster] ret: true
[000.3] [gaster] [libusb] Waiting for the USB handle with VID: 0x5AC, PID: 0x1227
[000.3] [gaster] CPID: 0x8960
[000.3] [gaster] Found the USB handle.
[000.3] [gaster] Stage: SETUP
[001.0] [gaster] SETUP won after 103 attempts: before the abort 0 to 0 bytes went out, under the limit of 1472 in 103 attempts
[001.0] [gaster] ret: true
[001.3] [gaster] [libusb] Waiting for the USB handle with VID: 0x5AC, PID: 0x1227
[001.3] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s for it to come back
[001.3] [gaster] CPID: 0x8960
[001.3] [gaster] Found the USB handle.
[001.3] [gaster] Stage: SPRAY
[001.4] [orchard] USB port reset: not needed, the device came back by itself after 0.1 s
[005.7] [gaster] ret: true
[005.8] [orchard] USB now: no Apple device
[005.8] [gaster] [libusb] Waiting for the USB handle with VID: 0x5AC, PID: 0x1227
[005.9] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s for it to come back
[006.1] [gaster] CPID: 0x8960
[006.1] [gaster] Found the USB handle.
[006.1] [gaster] Stage: PATCH
[006.1] [gaster] Unplug and replug the device now (at least 2 times)
[006.1] [gaster] ret: true
[006.2] [orchard] USB port reset: not needed, the device came back by itself after 0.3 s
[006.3] [orchard] USB now: Dfu at 1-1
[006.3] [gaster] [libusb] Waiting for the USB handle with VID: 0x5AC, PID: 0x1227
[006.4] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s for it to come back
[006.5] [gaster] CPID: 0x8960
[006.5] [gaster] Found the USB handle.
[006.5] [gaster] Now you can boot untrusted images.
[006.5] [orchard] gaster ended
[006.5] [orchard] busy CPU: the tool has ended, the busy cores stop
[006.6] [orchard] USB port reset: not needed, the device came back by itself after 0.2 s
[007.0] [orchard] 07:24:36.303 ibss: Sending the patched iBSS
[008.2] [orchard] 07:24:37.464 ibss: Waiting for the iBSS
[008.3] [orchard] 07:24:37.626 ibss: Sending the patched iBEC
[009.7] [orchard] 07:24:39.030 ibss: Waiting for the patched iBoot
[009.9] [orchard] USB now: no Apple device
[011.0] [orchard] 07:24:40.281 ibss: Sending the device tree
[011.0] [orchard] 07:24:40.294 ibss: Sending the trust cache
[011.0] [orchard] 07:24:40.304 ibss: Sending m1n1
[011.0] [orchard] 07:24:40.343 ibss: Starting m1n1
[011.1] [orchard] USB now: Recovery at 1-1
[012.3] [orchard] 07:24:41.601 launcher: start command sent for omarchy-a-9f4a3c7c-7.3.0-rc1-orchard-apple-4k
[012.3] [shown] ✓ Starting Omarchy A  it continues on your iPad
```

### 2.1 Các mốc bắt buộc

| Mốc | Giá trị / thời điểm chuẩn | Ý nghĩa |
|---|---|---|
| DFU vào | `05ac:1227`, `IBFL:1C` | Boot ROM, chưa pwn |
| gaster RESET | ~0,1 s | Reset USB state |
| gaster SETUP | ~0,3–3 s | Thắng race heap spray |
| gaster SPRAY | ~3–6 s | Chuẩn bị bộ nhớ exploit |
| gaster PATCH | ~6 s | Patch boot ROM, `ret: true` |
| Pwned DFU | `05ac:1227` + `PWND:[gaster]` | Điều kiện để gaster in `Now you can boot untrusted images` |
| iBSS | ~7 s | Apple iBSS đã patch |
| iBEC | ~8,3 s | Apple iBEC đã patch |
| DeviceTree / trust cache / m1n1 | ~11 s | m1n1 nhận quyền |
| Hệ Orchard | `05ac:4145`/`1014`, SSH `172.16.42.1` | Hệ đã cài chạy |

### 2.2 Điểm quan trọng nhất

Sau `Stage: PATCH -> ret: true`, thiết bị **drop khỏi USB** rồi phải quay lại
DFU pwned **trong khoảng 0,1–0,3 giây**. Trong log thành công:

```text
[006.1] Stage: PATCH
[006.1] Unplug and replug the device now (at least 2 times)
[006.1] ret: true
[006.2] USB port reset: not needed, the device came back by itself after 0.3 s
[006.3] USB now: Dfu at 1-1
[006.5] Now you can boot untrusted images.
```

Nếu cửa sổ này bị lỡ, boot ROM rời DFU và chạy iBoot → `05ac:1281`,
`IBFL:1D`. Khi đã `1281`, rút/cắm chỉ re-enumerate Recovery, không quay lại
DFU.

---

## 3. Log các lần thử ngày 2026-12-05

### 3.1 14:24 — `launch --disk`, không có run log

- Lệnh: `launch --disk ... --busy-cpu --ibss --wait 0 --port-reset 0`.
- Orchard 0.3.16 stock có lỗi: `disk_launch::launch()` không mở run log, nên
  `--log` bị bỏ qua và `ibss::start` **không tạo port-reset watcher**.
- Gaster mở device, pwn tới `device firmware changed`; sau đó device re-enum
  `1281` lúc 14:25:18. Gaster chờ `1227` đến timeout 14:26:47.
- User replug 14:26:54 và 14:27:09 — sau timeout, device đã Recovery; không
  thể cứu.
- Log: `logs/orchard-disk-attempt-20261205-142447.out`.

### 3.2 14:43 — hai launcher + log bị xóa

- Có hai launcher: PID `95449` (14:43:46) và PID `97250` (14:44:16). Launcher
  sau báo `device at 1-1 is in use`.
- Script của mình `rm -f logs/orchard-reference.log` lúc 14:44:16, đúng lúc
  PID `95449` đang mở file. Run log thành deleted inode; port-reset watcher
  đọc file mới và **không thấy** gaster `Waiting for USB handle`.
- Log deleted được cứu qua `/proc/95449/fd/4`:
  `logs/orchard-reference-attempt-20261205-144346-recovered.log`.
- Trong log, gaster chạy **hai lần**:

```text
[030.0] Starting gaster, limit 120 s
[034.8] [gaster] Stage: PATCH
[034.8] [gaster] Unplug and replug the device now (at least 2 times)
[034.8] [gaster] ret: true
[035.1] [orchard] USB now: Dfu at 1-1
[035.3] [orchard] USB now: no Apple device
[150.0] [orchard] gaster: tool time limit is up
```

```text
[208.9] Starting gaster, limit 120 s
[215.0] [gaster] Stage: PATCH
[215.0] [gaster] ret: true
[215.3] [orchard] USB now: Dfu at 1-1
[215.5] [orchard] USB now: no Apple device
[268.9] [orchard] USB now: Recovery at 1-1
```

- Kết luận: PATCH `ret: true`, device có quay lại DFU 0,2 s rồi drop tiếp;
  watcher bị hỏng nên không reset; gaster timeout; Orchard tự retry lần 2;
  lần 2 kết thúc Recovery.

### 3.3 14:50 — một launcher, monitor chạy đúng

- Lệnh: stock Orchard 0.3.16, `--ibss --busy-cpu --wait 0`, log mới
  `logs/orchard-reference-attempt-20261205-145044.log`.
- Không có duplicate; preflight PASS; DFU `05ac:1227`, `IBFL:1C`.
- Diễn biến:

```text
[008.2] [gaster] Stage: PATCH
[008.2] [gaster] Unplug and replug the device now (at least 2 times)
[008.2] [gaster] ret: true
[008.5] [gaster] Waiting for the USB handle
[008.6] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s
[020.6] [orchard] USB port reset 1: ... off and on again, 12.0 s after the device dropped
[026.2] [orchard] USB port reset 2: ... 17.6 s after the device dropped
[031.8] [orchard] USB port reset 3: ... 23.2 s after the device dropped
[036.8] [orchard] USB port reset: gave up after 3 resets, the device did not come back
[120.1] [orchard] gaster: tool time limit is up
```

- Sau mỗi reset, device quay lại **Recovery `1281`**, không phải DFU:

```text
[026.7] [orchard] USB now: Recovery at 1-1
[032.2] [orchard] USB now: Recovery at 1-1
```

- Đây là bằng chứng rõ nhất: **port-reset monitor tự động quá muộn**. Nó cắt
  VBUS sau ~12 s; lúc đó iPad đã boot iBoot. Ba lần reset chỉ lặp lại
  Recovery → iBoot → Recovery.

### 3.4 15:25 — Arch disk, MFI đã sạch, vẫn Recovery

Đây là lần chạy `./scripts/boot-ipad.sh arch` với watcher MFI hoạt động.
Preflight thấy `driver=none` (MFI đã unbind), nhưng kết quả vẫn:

```text
[003.2] [gaster] Stage: RESET
[008.7] [gaster] Stage: PATCH
[013.9] [gaster] Unplug and replug the device now (at least 2 times)
[013.9] [gaster] ret: true
[013.9] [orchard] USB now: Dfu at 1-1
[014.1] [orchard] USB now: no Apple device
[017.3] [orchard] USB now: Recovery at 1-1
```

- MFI không còn bind, nên **MFI không phải nguyên nhân duy nhất**.
- Device quay lại DFU 0,2 s rồi tự drop; **3,2 s sau** nó thành Recovery
  `1281`.
- Log không có dấu hiệu người dùng rút/cắm cáp tại 13,9–17,3 s. Không có
  `PWND:[gaster]`.
- Port-reset đầu tiên ở 24,6 s là **sau khi** device đã Recovery; nó không
  phải nguyên nhân của lần Recovery này.

Kết luận: sau PATCH, cần **thao tác tay trong ~3 s**: rút cáp, giữ Home, cắm
lại. Nếu không, boot ROM chạy iBoot và vào Recovery. Script đã thêm prompt
chuẩn bị trước khi launch và tách cảnh báo `PATCH` / `NOW`.

### 3.5 15:30 — Arch disk, replug tay đúng lúc, host `-110`

Lần này có prompt chuẩn bị, MFI `driver=none`, và người dùng đã replug tay.
Kernel log:

```text
15:31:43 usb 1-1: New USB device found, idVendor=05ac, idProduct=1227
15:31:48 usb 1-1: unable to read config index 0 descriptor/start: -110
15:31:48 usb 1-1: can't read configurations, error -110
15:31:48 usb 1-1: new high-speed USB device number 55 using xhci_hcd
15:31:49 usb 1-1: New USB device found, idVendor=05ac, idProduct=1227
15:31:54 usb 1-1: unable to read config index 0 descriptor/start: -110
...
15:32:15 usb 1-1: device descriptor read/8, error -110
```

- Replug tay đã tạo đúng `05ac:1227` (tiến bộ so với 15:25).
- Nhưng host không đọc nổi configuration descriptor: `-110` lặp nhiều lần.
- Đã dừng theo quy tắc `-110`; device rơi khỏi USB.
- Đây là blocker **USB re-enumeration của host/controller**, không còn là
  MFI hay Arch image.

---

## 4. Vì sao cứ lỗi? (tổng hợp)

### 4.1 Điều đã chứng minh

- Không phải cáp/cổng: cùng cổng `1-1`, cùng controller `65:00.3` đã đi qua
  RESET/SETUP/SPRAY/PATCH và `ret: true`.
- Không phải quyền USB: device node writable, gaster mở được handle và chạy
  exploit.
- Không phải image Arch: các lần này chưa tới iBSS/iBEC/m1n1; lỗi xảy ra
  trước đó.
- Không phải checkm8 fail: cả 4 stage đều `ret: true`.

### 4.2 Nút thắt

**Thiết bị không quay lại pwned DFU sau PATCH.** Nó drop, rồi hoặc:
- không quay lại trong 120 s (khi watcher hỏng), hoặc
- quay lại **Recovery `1281`** sau khi port reset (khi watcher chạy).

### 4.3 Khác biệt với lần cài thành công 2026-12-04 06:58

Đây là câu trả lời trực tiếp cho “lúc đầu chạy được, sao giờ lỗi”.

Lần cài thành công dùng wrapper `scripts/ibss-install-pty.sh` (và
`ibss-install-only.sh`), trong đó **ngay sau khi thấy DFU** có bước:

```sh
timeout 10 pkexec sh -c '
  rmmod apple_mfi_fastcharge 2>/dev/null || true
  udevadm control --reload 2>/dev/null || true
  udevadm trigger --subsystem-match=usb 2>/dev/null || true
'
sleep 1
orchard install ... --ibss ...
```

Log thành công `logs/install-pty-20261204-065804.log`:

```text
[010.4] [gaster] Stage: PATCH
[010.4] [gaster] ret: true
[010.6] [orchard] USB now: Dfu at 1-1
[010.7] [gaster] Now you can boot untrusted images.
[010.8] [orchard] USB port reset: not needed, the device came back by itself after 0.2 s
[011.2] [orchard] ibss: Sending the patched iBSS
```

Các lần launch 2026-12-05 **không unload `apple_mfi_fastcharge`**. Kiểm tra
hiện tại:

```text
$ lsmod | grep mfi
apple_mfi_fastcharge    16384  0

$ readlink /sys/bus/usb/devices/1-1/driver
../../../../../../bus/usb/drivers/apple-mfi-fastcharge
```

Kernel log current:

```text
apple-mfi-fastcharge 1-1: usbfs: process 117432 (tool) did not claim interface 0 before use
apple-mfi-fastcharge 1-1: device firmware changed
apple-mfi-fastcharge 1-1: USB disconnect, device number 37
```

Đây là khác biệt host-side rõ nhất: driver MFi bind vào DFU device, trong khi
lần cài thành công đã `rmmod` nó trước khi gaster chạy. Nó không làm gaster
fail 4 stage, nhưng làm mất interface/khôi phục DFU sau PATCH.

Lần chạy script 15:13 và 15:21 cho thấy `modprobe -r` unload được nhưng udev
**reload và bind lại** trước khi preflight chạy:

```text
apple_mfi_fastcharge: unloaded/unbound
...
WARN  apple_mfi_fastcharge is loaded
FAIL  MFI driver bound to /sys/bus/usb/devices/1-1
```

`install ... /bin/false` và `drivers_autoprobe=0` **không đủ** trên máy này:
udev vẫn load module và driver core bind lại device. Vì vậy script hiện tại
chạy thêm một **watcher root**:

- theo dõi đúng device DFU (`1-1`);
- mỗi 100 ms, nếu driver link là `apple-mfi-fastcharge`, ghi tên device vào
  `/sys/bus/usb/drivers/apple-mfi-fastcharge/unbind`;
- chạy trong lúc gaster (mặc định 150 s), tự dừng khi script kết thúc.

Preflight trong script chạy với `ORCHARD_ALLOW_MFI=1` (bỏ qua FAIL tạm thời);
sau preflight script kiểm tra lại driver link lần cuối và chỉ launch khi đã
unbound. Nếu watcher không clear được, script dừng trước khi gaster.

Bằng chứng phụ: `logs/install-disk-20261204-195407.log` (19:54, đường
`install --disk`, không unload MFi) có **cùng kiểu lỗi**: device drop lúc
0,3 s, port reset 3 lần → Recovery, rồi cuối cùng DFU quay lại lúc 54,7 s
sau khi có thao tác cắm lại. Vậy lỗi này không phải mới xuất hiện; nó xuất
hiện khi thiếu bước unload MFi/replug đúng lúc.

### 4.4 Các giả thuyết còn lại

| Giả thuyết | Bằng chứng | Mức độ |
|---|---|---|
| **Chưa replug tay đúng lúc** — device drop 0,2 s rồi thành Recovery sau 3,2 s; chưa có log thao tác tay trong cửa sổ đó | 15:25 driver=none, MFI sạch, vẫn không có `PWND:[gaster]`; prompt chỉ xuất hiện ở 13,9 s | **Cao nhất** |
| **Pin yếu / brownout** — iPad không đủ pin để giữ trạng thái pwned qua cú drop | **Đã loại trừ**: lần Orchard boot thành công chỉ 20%; hiện tại 60% | **Loại trừ** |
| **`apple_mfi_fastcharge`** — bind vào DFU device | Đã thử unload/unbind + watcher; 15:25 driver=none nhưng vẫn lỗi | **Đã loại trừ một phần** |
| **Host USB re-enumeration** — cửa sổ 0,1–0,3 s bị lỡ | Cùng cổng đã qua 4 stage; re-enum sau PATCH có thể trễ | Trung bình |
| **Watcher/port reset sai thiết kế cho A7** | 10 s settle quá lâu; 3 reset đều thành Recovery | **Đã xác nhận** |

### 4.5 Điều chưa thử đúng

Đã thử MFI sạch (15:25) nhưng vẫn lỗi. Các biến còn lại:
1. Replug tay **trong ~3 s sau dòng `Unplug and replug`**, giữ Home khi cắm
   lại; lặp lần 2.
2. Pin được sạc đầy/ổn định trước khi thử.
3. Kiểm tra serial sau replug có `PWND:[gaster]` hay không.

Đó là ba biến còn lại trước khi kết luận phần cứng.

---

## 5. Quy trình đúng cho lần tới

### 5.0 Một script duy nhất — `scripts/boot-ipad.sh`

Không chạy lẻ từng bước nữa. Script làm toàn bộ phần host:

- cài rule 70 nếu thiếu;
- stop `usbmuxd`;
- chờ DFU `05ac:1227`;
- tạo `/run/modprobe.d/99-orchard-no-mfi.conf`, tạm đặt
  `/sys/bus/usb/drivers_autoprobe=0`, rồi unload/unbind
  `apple_mfi_fastcharge`; chạy thêm một watcher root unbind lại mỗi 100 ms
  trong lúc gaster (vì udev vẫn reload/bind lại được); tự restore autoprobe
  khi script kết thúc;
- kiểm tra node writable + preflight;
- từ chối nếu đã có launcher khác;
- chạy Orchard một lần với log riêng;
- chạy watchdog 100 ms: log USB (product/driver/serial/MFi/autoprobe/
  port-disable) + `journalctl -k -f`, để không bỏ lỡ chuyển `1227 → 1281`;
- in live các stage gaster, cảnh báo `PATCH`, và kết quả cuối.

`NOW` chỉ là dòng log sau khi gaster đã PATCH xong; nó **không tạo khoảng
chờ**. Device tự drop 0,2–0,4 s sau đó. Watchdog ghi lại chính xác diễn biến;
muốn có khoảng chờ thật phải sửa/pause gaster worker, không phải script tail.

Cách dùng:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb

# Boot hệ Orchard đã cài (reference)
./scripts/boot-ipad.sh

# Hoặc boot ảnh Arch/offline từ host, không ghi NAND
./scripts/boot-ipad.sh disk \
  /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img

# Chỉ setup + preflight, không launch
./scripts/boot-ipad.sh --setup-only

# Sau khi boot xong, bỏ block MFi tạm thời (nếu cần cho checkra1n)
./scripts/boot-ipad.sh --cleanup-mfi
```

Script cần `sudo` cho rule/udev/module; chạy trong terminal để nhập mật khẩu
một lần. Nếu chạy qua systemd, cần NOPASSWD cho các lệnh đó hoặc chạy
`--setup-only` trước.

Script tạo `/run/modprobe.d/99-orchard-no-mfi.conf` để udev không auto-load
lại MFi trong lúc gaster chạy. File này nằm trong tmpfs, mất khi reboot host;
`--cleanup-mfi` xoá sớm và load lại module nếu cần checkra1n.

Sau khi script in “waiting for DFU”, làm Power+Home cold reset. Script tự bắt
DFU và chạy tiếp. Tại `Stage: PATCH`, nếu device không tự quay lại
`1227 + PWND:[gaster]`, làm theo hướng dẫn trên màn hình: rút cáp, giữ Home,
cắm lại, giữ Home ~5 s.

### 5.1 Trước khi thử (thủ công, nếu không dùng script)

1. Không cần sạc thêm để loại trừ pin: Orchard boot thành công ở 20%, hiện tại
   60%. Pin không phải nguyên nhân.
2. Power cycle thật sạch:
   - Giữ Power 10–15 s.
   - Giữ Power + Home ~10 s.
   - Thả Power, giữ Home ~5 s.
3. Kiểm tra host:

```sh
lsusb -d 05ac:1227
cat /sys/bus/usb/devices/1-1/serial   # phải IBFL:1C
```

4. **Unload MFi ngay sau khi DFU đã lên** (bước quan trọng, giống script cài
   thành công):

```sh
sudo modprobe -r apple_mfi_fastcharge
lsmod | grep mfi || echo "apple_mfi_fastcharge unloaded"
readlink /sys/bus/usb/devices/1-1/driver   # không còn apple-mfi-fastcharge
```

5. Preflight phải PASS; preflight đã có check MFI:

```sh
./scripts/preflight-ipad-boot.sh
```

6. Không chạy hai launcher. Kiểm tra:

```sh
pgrep -af '[o]rchard.*launch|/run/.tmp.*/[t]ool pwn'
```

### 5.2 Một lần thử duy nhất

Trong terminal 1, chạy launch với monitor trễ 15 s (để có thời gian replug
tay; không dùng `--port-reset 0`):

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
LOG=logs/orchard-reference-$(date +%Y%m%d-%H%M%S).log
echo "$LOG" > logs/orchard-reference-current.txt
ORCHARD_PORT_RESET_SECONDS=15 \
  ./scripts/orchard-stable.sh launch \
    --ibss --busy-cpu --wait 0 \
    --log "$LOG"
```

Trong terminal 2, theo dõi live:

```sh
tail -F "$(cat /mnt/vault/dev/hardware-lab/ipad-jb/logs/orchard-reference-current.txt)" \
  | grep --line-buffered -E 'Stage:|Unplug|USB port reset|Now you|Recovery|error'
```

### 5.3 Thao tác tại PATCH

Khi thấy:

```text
[gaster] Stage: PATCH
[gaster] Unplug and replug the device now (at least 2 times)
```

làm ngay:

1. Rút cáp USB.
2. Giữ **Home**.
3. Cắm cáp lại, vẫn giữ Home ~5 s.
4. Kiểm tra host:

```sh
lsusb -d 05ac:1227
cat /sys/bus/usb/devices/1-1/serial
```

Kỳ vọng:

```text
CPID:8960 ... IBFL:1C ... PWND:[gaster]
```

Nếu thấy `PWND:[gaster]` → gaster phải in:

```text
Now you can boot untrusted images.
```

Nếu vẫn `IBFL:1D` / `1281` → làm lại lần 2 (rút, giữ Home, cắm lại). Nếu vẫn
Recovery, dừng; ghi F32 và chuyển sang kiểm tra pin/hub/route khác.

### 5.4 Điểm dừng

Dừng ngay nếu:

- hai lần `-110` / `unable to read config descriptor`;
- device drop hai lần;
- `exploit attempt 2` trở lên;
- 120 s không tiến triển;
- device đã `1281` mà không có `PWND:[gaster]`.

Dừng:

```sh
systemctl --user stop orchard-reference 2>/dev/null || true
pkill -TERM -f '[o]rchard-patched launch'
pkill -TERM -f '/run/.tmp.*/[t]ool pwn'
```

---

## 6. Chỉ mục log

| File | Nội dung |
|---|---|
| `logs/orchard-reference-success-20261204-142429.log` | Flow thành công đầy đủ, dùng làm chuẩn |
| `logs/launch-ibss.log` | 5 run log gốc, gồm 3 lần thành công |
| `logs/install-pty-20261204-065804.log` | Lần cài Omarchy đầu tiên, có `rmmod` MFi, PATCH → DFU → iBSS |
| `logs/install-20261204-065146.log` | Lần cài trước đó, cùng flow gaster |
| `logs/install-disk-20261204-195407.log` | 19:54, không unload MFi: port reset 3 lần → Recovery, sau đó DFU quay lại |
| `scripts/ibss-install-pty.sh` | Wrapper cài có bước `rmmod apple_mfi_fastcharge` |
| `scripts/ibss-install-only.sh` | Bản wrapper không PTY, cùng bước unload MFi |
| `scripts/boot-ipad.sh` | Script boot một lần, gồm toàn bộ setup bắt buộc |
| `logs/orchard-reference-attempt-20261205-144346-recovered.log` | Attempt 14:43, log deleted được cứu, 2 lần gaster |
| `logs/orchard-reference-attempt-20261205-145044.log` | Attempt 14:50, monitor reset 3 lần → Recovery |
| `logs/orchard-reference-recovered.log` | Bản gốc recovered |
| `logs/orchard-reference-20261205-145044.log` | Bản gốc attempt 14:50 |
| `logs/orchard-disk-attempt-20261205-142447.out` | Attempt `--disk` 14:24 |
| `logs/launch-offline-debug.out` | Bản gốc attempt `--disk` |

Lệnh lấy kernel log tương ứng:

```sh
journalctl -k --since '2026-12-05 14:50:00' --until '2026-12-05 14:53:00' \
  --no-pager | grep -E 'usb 1-|usbfs|firmware|reset|Pongo'
```

---

## 7. Kết luận ngắn

- Orchard/checkm8 **không hỏng**; nó qua đủ RESET/SETUP/SPRAY/PATCH.
- MFI bind là một khác biệt so với lần cài 06:58, nhưng **không phải nguyên
  nhân duy nhất**: lần 15:25 MFI đã unbind (`driver=none`) mà device vẫn
  drop và thành Recovery sau 3,2 s.
- Nút thắt là cửa sổ pwned DFU 0,1–0,3 s sau PATCH. Script đã thêm prompt
  chuẩn bị và cảnh báo `NOW`; cần **rút cáp, giữ Home, cắm lại trong ~3 s**.
- Pin đã bị loại trừ: lần Orchard boot thành công chỉ 20%; hiện tại 60%.
  Không cần sạc thêm để chẩn đoán.
- Nếu vẫn thất bại sau khi MFi sạch, pin đầy và replug tay đúng cửa sổ, mới
  kết luận phần cứng USB/PMU và chuyển route (`checkra1n`/`palera1n`,
  powered hub, host khác).
