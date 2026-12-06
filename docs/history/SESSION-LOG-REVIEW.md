# Session log review — Orchard/Arch boot, 2026-12-04 → 2026-12-05

> Start with the [current agent handoff](../AGENT-PROMPT-IPAD-BOOT.md) for the live-state checks and low-memory Arch image. This page preserves earlier experiments and procedures.

Cập nhật: 2026-12-05 15:45. Đây là bản ghi chú **đọc lại toàn bộ log** từ đầu
phiên: cài Orchard thành công, các lần boot Orchard, các lần `--disk`/Arch, và
các lần thử bằng `scripts/boot-ipad.sh`.

Thiết bị: iPad Air 1 (`j71`), ECID `000005b42bbeff90`, serial
`DLXLQ3CAF4YH`, CPID `8960`, BDID `10`.

---

## 1. Kết luận trước

- Quy trình đầu phiên **đúng**: chỉ cần **một lần vào DFU**. Sau PATCH,
  device tự quay lại `05ac:1227` trong 0,1–0,3 s; gaster bắt được và in
  `Now you can boot untrusted images`.
- Các lần sau không phải do thiếu một bước bắt buộc. Chúng khác ở **trạng thái
  host/device**, ở **MFI driver**, và ở các **lớp watcher/tail** được thêm vào
  có thể làm lệch cửa sổ 0,1–0,3 s.
- MFI là khác biệt thật, nhưng **không phải nguyên nhân duy nhất**: lần 15:25
  MFI đã sạch (`driver=none`) mà device vẫn tự thành Recovery sau 3,2 s.
- Lần 15:30 bạn replug tay đúng: host đã thấy `1227`, nhưng đọc configuration
  descriptor lỗi `-110`; đây là blocker USB re-enumeration của host/controller.

---

## 2. Dòng thời gian đầy đủ

### 2026-12-04 06:45–06:52 — các lần cài đầu

| Thời điểm | Log | Kết quả |
|---|---|---|
| 06:45:49 | `logs/install-20261204-064549.log` | Chỉ có header, không có tiến triển |
| 06:46:08 | `logs/install-20261204-064608.log` | Chỉ có header, không có tiến triển |
| 06:51:46 | `logs/install-20261204-065146.log` | Gaster PATCH 31,1 s → `Now` 31,4 s → iBSS 31,9 s → m1n1 36,3 s; tới màn hình install nhưng không có TTY, dừng ở `install pressed` 42,7 s |
| 06:52:45 | `logs/install-pty-20261204-065245.log` | Attach vào payload đang chạy; báo `missing field 'protocol'`; không cài |

Log 06:51:46 cho thấy gaster đã thành công **không cần replug tay**:

```text
[031.1] [gaster] Stage: PATCH
[031.1] [orchard] USB port reset: not needed, the device came back by itself after 0.3 s
[031.2] [orchard] USB now: Dfu at 1-1
[031.4] [gaster] Now you can boot untrusted images.
[031.9] ibss: Sending the patched iBSS
[036.3] ibss: Starting m1n1
```

### 2026-12-04 06:58 — cài Omarchy thành công

Wrapper: `scripts/ibss-install-pty.sh`. Log:
`logs/install-pty-20261204-065804.log`.

```text
[001.9] [orchard] Starting gaster, limit 120 s
[001.9] [orchard] USB now: Dfu at 1-1
[001.9] [gaster] Stage: RESET
[002.1] [gaster] Stage: SETUP
[006.2] [gaster] Stage: SPRAY
[010.1] [orchard] USB port reset: the device dropped after the exploit; waiting 10.0 s
[010.2] [orchard] USB now: no Apple device
[010.4] [gaster] Stage: PATCH
[010.4] [orchard] USB port reset: not needed, the device came back by itself after 0.3 s
[010.6] [orchard] USB now: Dfu at 1-1
[010.7] [gaster] Now you can boot untrusted images.
[010.8] [orchard] USB port reset: not needed, the device came back by itself after 0.2 s
[011.2] ibss: Sending the patched iBSS
[012.5] ibss: Sending the patched iBEC
[015.6] ibss: Starting m1n1
```

Kết thúc cài:

```text
[048.9] plan written ... partitions {"boot":"/dev/asp0n1p1","root":"/dev/asp0n1p2"}
[118.5] stream root image (verified on the device): 765.1 MB in 69.6 s
[124.3] 100% Written and checked
[124.3] ✓ Omarchy A is starting
[124.3] Installed in 104.1s
[180.1] ✓ Omarchy A is ready
```

Điều kiện lúc đó:

- wrapper chạy `rmmod apple_mfi_fastcharge` + `udevadm control --reload` +
  `udevadm trigger` **trước** Orchard, rồi `sleep 1`;
- chỉ một lần DFU;
- không có watcher/tail/watchdog bên ngoài;
- GPT trống/không có hệ cài cũ;
- host còn “sạch”, ít reset USB.

### 2026-12-04 08:33–14:24 — các lần launch Orchard reference

Nguồn: `logs/launch-ibss.log`, 5 run.

| Run | Thời điểm | Kết quả |
|---|---|---|
| 1 | 08:33:11 | FAIL: rule USB `/etc/udev/...` read-only; `pkexec`/`sudo` không cài được rule |
| 2 | 08:35:07 | FAIL: `pkexec` NotAuthorized; `sudo` lỗi sudoers |
| 3 | 09:10:47 | PASS: PATCH 6,4 s → `Now` 6,7 s → iBSS 7,2 s → m1n1 11,1 s |
| 4 | 10:03:31 | PASS: PATCH 7,2 s → `Now` 7,5 s → iBSS 7,9 s → m1n1 12,0 s |
| 5 | 14:24:29 | PASS: PATCH 6,1 s → `Now` 6,5 s → iBSS 7,0 s → m1n1 11,0 s |

Run 5 (14:24:29) là log reference đầy đủ:

```text
[005.7] [gaster] ret: true
[005.8] [orchard] USB now: no Apple device
[005.9] [orchard] USB port reset: waiting 10.0 s
[006.1] [gaster] Stage: PATCH
[006.1] [gaster] Unplug and replug the device now (at least 2 times)
[006.1] [gaster] ret: true
[006.2] [orchard] USB port reset: not needed, came back by itself after 0.3 s
[006.3] [orchard] USB now: Dfu at 1-1
[006.5] [gaster] Now you can boot untrusted images.
[007.0] ibss: Sending the patched iBSS
[011.0] ibss: Starting m1n1
[012.3] ✓ Starting Omarchy A
```

Các run 3/4/5 đều **không replug tay**. Device tự quay lại DFU.

### 2026-12-04 19:54 — install `--disk` đầu tiên gặp đúng lỗi hiện tại

Nguồn: `logs/install-disk-20261204-195407.log`.

```text
[000.2] Starting gaster, limit 120 s
[000.3] USB port reset: the device dropped ... waiting 10.0 s
[000.4] USB now: no Apple device
[003.7] USB now: Recovery at 1-1
[010.9] USB port reset 1 ...
[016.5] USB port reset 2 ...
[022.1] USB port reset 3 ...
[027.1] USB port reset: gave up after 3 resets
[046.4] USB now: no Apple device
[054.7] USB now: Dfu at 1-1
[054.7] gaster Stage: RESET
[059.4] USB now: no Apple device
[059.6] Stage: PATCH
[059.7] USB port reset: not needed, came back after 0.3 s
[060.0] Now you can boot untrusted images.
[064.9] Starting m1n1
[107.5] ✓ ipad-work is installed in the disk file
```

Điểm quan trọng:

- cùng kiểu lỗi đã có từ 19:54 hôm trước, **không phải mới**;
- sau 3 port reset, device không về DFU; đến 54,7 s mới có `1227` (thao tác
  cắm lại), gaster mới thành công;
- chứng minh lỗi là **USB re-enumeration/timing**, không phải image.

### 2026-12-05 02:19 — install-disk lỗi rule USB

`logs/install-disk-20261205-021955.log`:

```text
[011.3] usb access: installing the USB rule failed ... sudo: a password is required
```

Không có gaster; không phải lỗi boot.

### 2026-12-05 04:04 — launch disk debug bị dừng nhiều lần

`logs/launch-disk-arch-v3-debug.out`: nhiều lần
`error: gaster: tool interrupted by signal 15`; không có log gaster đầy đủ.
Đây là các lần bị dừng chủ động, không dùng làm bằng chứng boot.

### 2026-12-05 12:xx–14:24 — `launch --disk` offline debug

- Command dùng `--disk ... --port-reset 0`.
- Device DFU 016 → gaster mở node 017 → 14:25:18 device thành Recovery
  `1281`, `IBFL:1D`; gaster timeout 14:26:47.
- User replug 14:26:54 / 14:27:09 sau timeout; device đã Recovery, vẫn
  `1281`.
- Nguyên nhân: stock `launch --disk` **không mở runlog**, nên `--log` bị bỏ
  qua và `ibss::start` **không tạo port-reset watcher**. Kernel USB core tự
  reset cổng; không có monitor.
- Log: `logs/launch-offline-debug.out`.

### 2026-12-05 14:37 — build `orchard-disklog`

- Build `OrchardLinux/tools@2cc109fa3ad7` với `disk_launch` mở runlog
  (`--log`) + `capture_stderr(true)`, rule path `/run/udev`.
- Binary `~/.local/bin/orchard-disklog`, SHA-256 `beb8d7a1…`.
- Test `--list --log`: stock không tạo file; bản sửa tạo file.

### 2026-12-05 14:43 — reference, hai launcher + log bị xóa

- PID 95449 (14:43:46) và 97250 (14:44:16) tranh device.
- Script xóa `logs/orchard-reference.log` đang mở của 95449 → deleted inode;
  watcher đọc file mới, không thấy gaster.
- Log cứu qua `/proc/95449/fd/4`:
  `logs/orchard-reference-attempt-20261205-144346-recovered.log`.
- Gaster PATCH `ret: true` hai lần (34,8 s và 215,0 s); device quay lại DFU
  0,2 s rồi drop; không reset; timeout 150 s; lần 2 Recovery.

### 2026-12-05 14:50 — reference, monitor chạy đúng

- PATCH 8,2 s; device drop 8,6 s.
- Monitor chờ 10 s, reset cổng 3 lần (20,6 / 26,2 / 31,8 s); mỗi lần device
  quay lại **Recovery 1281**.
- Gaster timeout 120,1 s.
- Log: `logs/orchard-reference-attempt-20261205-145044.log`.

### 2026-12-05 15:05–15:21 — thử script `boot-ipad.sh`

- 15:05/15:13/15:21: preflight FAIL vì `apple_mfi_fastcharge` vẫn bind.
- Đã thêm modprobe.d `install /bin/false`, `drivers_autoprobe=0`, rồi watcher
  unbind 100 ms.
- 15:21 `--setup-only` PASS với `driver=none`; 15:21 `arch` vẫn FAIL vì
  udev rebind trước preflight (log `boot-ipad-20261205-152121.out`).

### 2026-12-05 15:25 — Arch disk, MFI sạch, không replug tay

- Preflight `driver=none`; watcher active.
- Log `boot-ipad-20261205-152544.log`:

```text
[008.7] Stage: PATCH
[013.9] Unplug and replug ...
[013.9] ret: true
[013.9] USB now: Dfu at 1-1
[014.1] USB now: no Apple device
[017.3] USB now: Recovery at 1-1
```

- Device tự drop 0,2 s rồi thành Recovery sau 3,2 s.
- Không có dấu hiệu replug tay trong 13,9–17,3 s; không có `PWND:[gaster]`.
- MFI không còn là nguyên nhân duy nhất.

### 2026-12-05 15:30 — Arch disk, replug tay, host `-110`

- Log `boot-ipad-20261205-153051.log`:
  PATCH 19,0 s; `Unplug` 19,1 s; drop 19,5 s.
- Người dùng replug; kernel:

```text
15:31:43 usb 1-1: New USB device found, 05ac:1227
15:31:48 usb 1-1: unable to read config index 0 descriptor/start: -110
15:31:48 usb 1-1: can't read configurations, error -110
15:31:48 usb 1-1: new high-speed USB device number 55
15:31:49 usb 1-1: New USB device found, 05ac:1227
15:31:54 usb 1-1: unable to read config index 0 descriptor/start: -110
...
15:32:15 usb 1-1: device descriptor read/8, error -110
```

- Replug đã tạo đúng `1227` (tiến bộ), nhưng host không đọc nổi descriptor;
  device rơi khỏi USB. Đã dừng theo quy tắc `-110`.

### 2026-12-05 16:05 — minimal mode, nhưng host chưa reboot

- Log `logs/boot-ipad-20261205-160507.log`, console `.out`:
  `mode=disk minimal=1`; preflight `driver=none`, node `060`.
- Gaster qua đủ stage; PATCH 16,9 s, device tự về DFU sau 0,4 s; rồi drop.
- Host re-enumerate lỗi liên tục: **20 lần** `-110`/`-90`; gaster timeout
  122,2 s; 3 port reset; device không trở lại.
- **Đây chưa phải test sau reboot**: host boot lúc **14:13** (`who -b`),
  uptime ~1 giờ 53 phút tại 16:07; USB stack đã bẩn từ các lần trước.
- Kernel cho thấy `apple_mfi_fastcharge` **reload lúc 16:05:20**, giữa SETUP,
  12 s sau `rmmod`; sau đó có
  `apple-mfi-fastcharge 1-1: usbfs: process ... (tool) did not claim interface 0`.
  Minimal bản cũ chưa block auto-load, nên MFi đã quay lại trong lúc gaster
  chạy.
- Đã sửa minimal: chặn auto-load bằng
  `/run/modprobe.d/99-orchard-no-mfi.conf` nhưng vẫn không watcher/watchdog/
  tail/autoprobe. Cần **reboot host thật** rồi chạy lại.

### 2026-12-05 16:15 — minimal mode trên host reboot sạch (boot 16:12)

- Log `logs/boot-ipad-20261205-161411.log`, console `.out`:
  `mode=disk minimal=1`; preflight MFI `unloaded`, `driver=none`, node `004`.
- Gaster nhanh và sạch: RESET 2,8 s; SETUP thắng sau **298 lần / 1,8 s**;
  SPRAY 5,2 s; PATCH 8,8 s, `ret: true`.
- Device tự về DFU sau **0,4 s** (`USB now: Dfu at 1-1`, serial `IBFL:1C`);
  rồi drop lần nữa ở 9,1–9,3 s.
- Host không đọc nổi configuration descriptor: `-110`, rồi `-90`, lặp lại;
  port bị disable; gaster timeout; **không có `PWND:[gaster]`**.
- Đây là **test sau reboot thật** (host boot 16:12), nên có thể nói: **lần này
  reboot host không sửa được lỗi**; host USB stack không đủ giải thích, chưa
  loại trừ tuyệt đối.
- Kernel vẫn ghi `usbcore: registered new device driver apple-mfi-fastcharge`
  lúc 16:15:18 dù `/run/modprobe.d/99-orchard-no-mfi.conf` có
  `install ... /bin/false` và `modprobe --showconfig` thấy nó. Tức udev/
  libkmod **bỏ qua install override**. Đã thêm `drivers_autoprobe=0` vào
  minimal (process-free) để chặn bind.
- **Host laptop đang chạy pin**: `ACAD online=0`, BAT1 `Discharging` 95%,
  USB-C source `Discharging`. Cần cắm sạc laptop trước lần thử tiếp.

### 2026-12-05 16:24 — minimal + autoprobe, nhưng autoprobe không được ghi

- Log `logs/boot-ipad-20261205-162433.log`, console `.out`:
  `mode=disk minimal=1`; script mới in
  `minimal: autoprobe=0 + MFI block + rmmod + ...`.
- Gaster rất nhanh: SETUP thắng sau **30 lần / 0,2 s**, SPRAY 5,2 s,
  PATCH 9,5 s, `ret: true`; device tự về DFU sau 0,4 s rồi drop ở 10,0 s.
- Kernel 16:25:05:
  `apple-mfi-fastcharge 1-1: usbfs: process ... (tool) did not claim interface 0`,
  rồi `reset high-speed USB device number 29`, `device firmware changed`,
  `USB disconnect`. MFI **vẫn bind đúng lúc PATCH**.
- Nguyên nhân: `set_autoprobe()` có
  `[ -w /sys/bus/usb/drivers_autoprobe ] || return 0`. File thuộc root nên
  user `will` không ghi được; hàm **return 0 mà không làm gì**, không log
  WARN. Vì vậy `autoprobe=0` chưa bao giờ được đặt trong các lần trước.
- Đã sửa: bỏ kiểm tra `-w`, luôn ghi qua `sudo tee`, và log giá trị thật
  `autoprobe: 0 (was 1)`. Cleanup vẫn restore như cũ.
- Đây là khác biệt có cơ chế rõ ràng: MFI reset/disconnect ngay tại PATCH.
  Cần chạy lại sau khi sửa; kiểm tra log có `autoprobe: 0`.

---

## 3. So sánh lần thành công và lần lỗi

| Yếu tố | Thành công 06:58 / 14:24 | Lỗi 15:25 / 15:30 |
|---|---|---|
| DFU | một lần, sạch `IBFL:1C` | một lần, sạch `IBFL:1C` |
| MFI | `rmmod` trước gaster | 15:25 `driver=none`; 15:30 sạch |
| Gaster | RESET/SETUP/SPRAY/PATCH đều `ret: true` | giống |
| Sau PATCH | device tự về DFU 0,1–0,3 s; gaster bắt được | device về DFU 0,2 s rồi drop; gaster không bắt |
| Replug tay | không cần | 15:25 không có; 15:30 có, host `-110` |
| Host | còn sạch, ít reset | uptime lâu, nhiều reset/checkm8 |
| iPad | GPT trống; pin lúc boot Orchard chỉ **20%** vẫn thành công | đã cài hệ, nhiều attempt; hiện **60%** → pin không phải nguyên nhân |
| Process phụ | gần như không | preflight, MFI watcher, tail, watchdog |
| Route | install/launch `--ibss` | `launch --disk --ibss` + patched disklog |

Không thấy khác biệt ở gaster worker/version Orchard/cổng `1-1`.

---

## 4. Các lỗi đã gặp và cách xử lý

1. **Rule USB / quyền host** — 08:33, 08:35, 02:19. Đã sửa bằng rule 70 +
   `udevadm trigger`.
2. **`launch --disk` không mở runlog/watcher** — 14:24. Đã build
   `orchard-disklog`.
3. **Hai launcher + xóa log đang mở** — 14:43. Đã sửa script lock/log riêng.
4. **MFI bind** — 14:50, 15:13, 15:21. Đã sửa preflight + block/unbind/watcher.
5. **Cửa sổ DFU 0,1–0,3 s sau PATCH** — 15:25. Device tự drop; gaster không
   bắt; cần replug tay đúng lúc hoặc giảm process phụ.
6. **Host `-110` sau replug** — 15:30. Replug tạo `1227` nhưng host không đọc
   descriptor; đây là blocker USB controller/stack.

---

## 5. Việc cần làm để tái lập quy trình đầu phiên

1. **Cắm sạc laptop** — host đang chạy pin (`ACAD online=0`); USB port có
   thể giới hạn dòng, làm link USB không ổn định sau PATCH.
2. **Đổi cáp Lightning + lật đầu cáp**, thử **cổng USB khác** (controller
   khác: `65:00.4`, `67:00.3`/`.4` nếu có). Đây là nghi phạm chính sau khi
   reboot sạch vẫn `-110`.
3. Không cần sạc thêm cho iPad: lần Orchard boot thành công chỉ 20%, hiện
   60%. Pin iPad đã bị loại khỏi giả thuyết.
4. Power cycle iPad → DFU `05ac:1227`, `IBFL:1C`.
5. Chạy **một lệnh**:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
export ORCHARD_PATCHED=$HOME/.local/bin/orchard-patched
./scripts/boot-ipad.sh --baseline arch   # trên kernel 7.3.6, autoprobe=1
```

6. Nếu vẫn `-110` sau khi đổi cáp/cổng và cắm sạc laptop, thử
   `./scripts/boot-ipad.sh reference` để kiểm tra đường boot Orchard đã cài
   (không dùng `--disk`). Nếu reference cũng fail, lỗi nằm ở phần cứng
   iPad/cáp/cổng; nếu reference chạy, lỗi nằm ở đường `--disk`/binary 0.3.15.

Hướng dẫn đầy đủ: [`MINIMAL-BOOT-GUIDE.md`](MINIMAL-BOOT-GUIDE.md).

---

## 6. Chỉ mục log

| File | Nội dung |
|---|---|
| `logs/install-pty-20261204-065804.log` | Cài Omarchy thành công, một DFU, không replug |
| `logs/install-20261204-065146.log` | Cài lần đầu, tới install screen nhưng không TTY |
| `logs/install-pty-20261204-065245.log` | Lỗi `missing field protocol` |
| `logs/install-disk-20261204-195407.log` | Cùng lỗi USB, sau đó DFU quay lại và cài disk thành công |
| `logs/launch-ibss.log` | 5 run launch Orchard; 3 thành công |
| `logs/launch-offline-debug.out` | `--disk` 14:24, không runlog |
| `logs/orchard-reference-attempt-20261205-144346-recovered.log` | 14:43, log deleted, 2 lần gaster |
| `logs/orchard-reference-attempt-20261205-145044.log` | 14:50, monitor reset 3 lần |
| `logs/boot-ipad-20261205-152121.out` | 15:21 preflight MFI fail |
| `logs/boot-ipad-20261205-152544.log` | 15:25 Arch, MFI sạch, không replug, Recovery |
| `logs/boot-ipad-20261205-153051.log` | 15:30 Arch, replug tay, host `-110` |
| `logs/boot-ipad-20261205-153051.out` | Console + preflight + prompt |
| `docs/BOOT-PROCESS-AUDIT.md` | So sánh quy trình đầu phiên và hiện tại |

Lệnh lấy kernel log cho lần 15:30:

```sh
journalctl -k --since '2026-12-05 15:31:20' --until '2026-12-05 15:32:30' \
  --no-pager | grep -E 'usb 1-1|usbfs|firmware|reset|Pongo'
```

---

## 7. Kết luận cuối

- Quy trình đầu phiên **không sai**; nó chỉ cần một DFU.
- MFI là một lỗi thật đã được xử lý, nhưng không đủ để giải thích lần 15:25.
- Lần 15:30 đã chứng minh replug tay tạo được `1227`; blocker là host không
  đọc descriptor (`-110`).
- **Lần 16:15 là test sau reboot host sạch (boot 16:12) và vẫn `-110`/`-90`**:
  lần này reboot host **không** sửa được lỗi. Host USB stack không đủ giải
  thích; chưa loại trừ tuyệt đối.
- Nghi phạm chính hiện tại: **link USB vật lý** (cáp/đầu Lightning/cổng) và
  **nguồn USB** (laptop đang chạy pin, `ACAD online=0`). Sau đó mới đến
  iPad USB/PMU hoặc đường `--disk`/binary 0.3.15.
- Việc cần làm: cắm sạc laptop, đổi cáp + lật đầu cáp, thử cổng/controller
  khác; chạy `--minimal arch` (đã thêm `autoprobe=0`). Nếu vẫn fail, chạy
  `reference` để tách lỗi phần cứng khỏi đường `--disk`.
- **Cập nhật 2026-12-05 19:10:** 7.3.7 là **false lead**; `-110` cũng có trên
  7.3.6 (boot `-5`, 04/12 05:52) và boot đó vẫn pwned 06:58. Yếu tố chính là
  replug timing + link vật lý. Sau m1n1, gadget 1014 phải có
  `bConfigurationValue=1`; `autoprobe=0`/`--minimal` gây NBD flap. Dùng
  `--baseline`; chưa kết luận image/cable.
  [Chi tiết](KERNEL-7.3.7-REGRESSION.md)
