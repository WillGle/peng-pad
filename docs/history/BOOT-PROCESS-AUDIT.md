# Audit quy trình boot — so sánh lần đầu thành công và hiện tại

Cập nhật: 2026-12-05 15:40.

> **Cập nhật 19:10:** 7.3.7 là **false lead**; `-110` cũng xuất hiện trên
> 7.3.6 (boot `-5`, 04/12 05:52) và boot đó vẫn pwned lúc 06:58. Yếu tố chính
> là **replug timing + link vật lý**. Sau m1n1, gadget 1014 phải được cấu hình
> (`bConfigurationValue=1`); `autoprobe=0`/`--minimal` gây NBD flap.
> [Chi tiết](KERNEL-7.3.7-REGRESSION.md)

> Bản ghi chú đầy đủ theo dòng thời gian, đọc lại toàn bộ log:
> [`SESSION-LOG-REVIEW.md`](SESSION-LOG-REVIEW.md).

Mục đích: kiểm tra lại **toàn bộ quy trình đầu phiên**, khi Orchard boot được
chỉ với **một lần vào DFU**, và xác định vì sao các lần sau phải replug/thất
bại.

## 1. Quy trình đã thành công (2026-12-04 06:58)

Wrapper: `scripts/ibss-install-pty.sh` (bản không PTY: `ibss-install-only.sh`).

```sh
# 1. chờ DFU 05ac:1227
# 2. ngay sau DFU:
pkexec sh -c '
  rmmod apple_mfi_fastcharge
  udevadm control --reload
  udevadm trigger --subsystem-match=usb
'
sleep 1
# 3. một lệnh Orchard duy nhất:
orchard install INDEX --no-split --yes --ssh --wait 0 --busy-cpu --ibss \
  --password-file ... --pin-file ... --log ...
```

Log `logs/install-pty-20261204-065804.log`:

```text
[010.1] [gaster] Stage: PATCH
[010.4] [gaster] ret: true
[010.6] [orchard] USB now: Dfu at 1-1
[010.7] [gaster] Now you can boot untrusted images.
[010.8] [orchard] USB port reset: not needed, the device came back by itself after 0.2 s
[011.2] [orchard] ibss: Sending the patched iBSS
[012.5] [orchard] ibss: Sending the patched iBEC
[015.6] [orchard] ibss: Starting m1n1
```

Điểm cốt lõi: **không replug tay**. Sau PATCH, device tự quay lại DFU trong
0,2 s và gaster bắt được. Chỉ một lần DFU là đủ.

## 2. Quy trình hiện tại (2026-12-05 15:30)

`./scripts/boot-ipad.sh arch` đã thêm:

- preflight;
- block `apple_mfi_fastcharge` bằng modprobe.d;
- `drivers_autoprobe=0`;
- MFI watcher loop 100 ms;
- live tail log;
- watchdog USB 100 ms + `journalctl -f`;
- prompt chuẩn bị/replug.

Kết quả:

```text
15:31:43 usb 1-1: New USB device found, 05ac:1227
15:31:48 usb 1-1: unable to read config index 0 descriptor/start: -110
...
15:32:15 usb 1-1: device descriptor read/8, error -110
```

MFI đã sạch (`driver=none`) nhưng host vẫn `-110` sau replug; device rơi khỏi
USB.

**16:15 — minimal mode sau reboot sạch (boot 16:12):** gaster qua đủ PATCH
nhanh (SETUP 1,8 s, PATCH 8,8 s), device tự về DFU sau 0,4 s, rồi host
`-110`/`-90` liên tục; port disable; gaster timeout; không có `PWND:[gaster]`.
**Reboot host không sửa được lỗi.** Kernel vẫn reload
`apple_mfi_fastcharge` dù có modprobe.d `install /bin/false` → udev/libkmod
bỏ qua override.

**16:24 — minimal + autoprobe:** script in `autoprobe=0` nhưng kernel vẫn
thấy MFI bind đúng lúc PATCH rồi reset/disconnect. Nguyên nhân:
`set_autoprobe()` kiểm tra `-w` trên file sysfs thuộc root, nên **return 0
mà không ghi gì**. Đã sửa: luôn ghi qua sudo và log giá trị thật. Đây là lần
đầu `autoprobe=0` thực sự sẽ có hiệu lực; cần chạy lại và xác nhận log
`autoprobe: 0 (was 1)`. Host laptop vẫn đang chạy pin (`ACAD online=0`), nên
vẫn nên cắm sạc laptop + đổi cáp/cổng nếu lần tới vẫn fail.

## 3. Khác biệt chính

| Yếu tố | Lần thành công 06:58 | Hiện tại 15:30 |
|---|---|---|
| Host | vừa khởi động, ít reset USB | uptime từ 14:13, rất nhiều reset/checkm8 |
| iPad | GPT trống, chưa có hệ cài | đã cài Orchard, boot entry tồn tại |
| Pin | lúc boot Orchard chỉ **20%** vẫn thành công | hiện **60%** → pin không phải nguyên nhân |
| MFI | `rmmod` một lần, không watcher | block + autoprobe + watcher loop |
| Process phụ | gần như không có | preflight, tail, watchdog, journalctl |
| Route | `orchard install --ibss` | `orchard-disklog launch --disk --ibss` |
| Gaster worker | orchard-worker-v0.1.4 | cùng worker, cùng pin |
| Cổng/controller | `1-1`, `65:00.3` | cùng `1-1`, `65:00.3` |
| Replug tay | không cần | phải replug; lần 15:30 host `-110` |

Không thấy khác biệt ở gaster/worker/version Orchard. Khác biệt nằm ở **trạng
thái host/device và các process phụ**, không phải thiếu bước bắt buộc.

## 4. Vì sao các lớp thêm có thể gây hại

`--busy-cpu` giữ 15 core bận, gaster chạy trên một core. Các vòng lặp phụ
(MFI watcher 100 ms, watchdog 100 ms, tail, journalctl) có thể preempt gaster
đúng cửa sổ 0,1–0,3 s sau PATCH. Lần thành công không có các vòng lặp này.

Port-reset monitor 10 s không tạo được DFU; nó chỉ reset sau khi device đã
Recovery. Vì vậy thêm watcher/autoprobe không giải quyết được timing.

## 5. Quy trình tối giản để kiểm tra lại

Mục tiêu: tái tạo đúng điều kiện 06:58, chỉ một lần DFU.

1. **Reboot host** (reset xHCI/USB stack; đây là biến chưa được loại trừ sau
   nhiều lần reset).
2. **Không cần sạc thêm để loại trừ pin**: Orchard boot thành công ở 20%,
   hiện tại 60%. Pin không phải nguyên nhân.
3. Power cycle iPad → DFU `05ac:1227`, `IBFL:1C`.
4. Chạy **một lệnh**, không watcher/tail/watchdog:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb

sudo rmmod apple_mfi_fastcharge 2>/dev/null || true
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=usb
sleep 1

ORCHARD_PATCHED="$HOME/.local/bin/orchard-disklog" \
  ./scripts/orchard-stable.sh launch \
    --disk /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img \
    --busy-cpu --ibss --wait 0 \
    --log logs/boot-minimal-$(date +%Y%m%d-%H%M%S).log
```

5. Không replug tay. Theo dõi log sau khi lệnh chạy; nếu device tự quay lại
   DFU và gaster in `Now you can boot untrusted images`, quy trình gốc đã
   được tái lập.
6. Nếu vẫn fail, lấy `journalctl -k` quanh thời điểm đó và dừng; lúc đó có
   thêm bằng chứng về host USB/controller. Pin là biến đã đổi trong baseline
   thành công, nhưng chưa loại trừ tuyệt đối.

## 6. Kết luận

- Quy trình đầu phiên **đúng** và chỉ cần một lần DFU.
- Các lần sau không phải do thiếu bước; do host/device đã khác và các lớp
  diagnostic thêm vào có thể làm lệch timing.
- Muốn kiểm tra lại: reboot host + sạc + chạy tối giản như mục 5, không dùng
  watcher trong lúc gaster.
- Nếu tối giản vẫn `-110`, đó là blocker USB/PMU của host/device, không phải
  script hay image Arch.
