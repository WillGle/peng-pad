# Baseline boot guide — tái lập flow 06:58

Mục tiêu: sau khi **reboot host**, boot ảnh Arch/offline bằng **một lần DFU**,
**một lệnh**, không watcher/tail/watchdog trong lúc gaster. Đây là cách kiểm
tra xem host USB còn tốt hay không, tách khỏi mọi lớp diagnostic đã thêm sau
này.

> **18:22:** kernel 7.3.6 là điều kiện cần nhưng **chưa đủ**. Dùng
> `--baseline` (autoprobe=1, không MFI block). `--minimal` (autoprobe=0) đã
> fail trên 7.3.6; chỉ dùng để so sánh.
> [Chi tiết](KERNEL-7.3.7-REGRESSION.md)

- Pin **không phải nguyên nhân**: Orchard boot thành công ở 20%, hiện 60%.
- Không ghi NAND: ảnh disk được phục vụ từ host.
- Không replug tay nếu device tự quay lại DFU.

---

## 0. Sau khi reboot host

**Cắm sạc laptop trước** (host đang chạy pin sẽ giới hạn dòng USB). Sau đó mở
terminal. Trước khi làm gì, kiểm tra host kernel:

```sh
uname -r                 # phải là 7.3.6 cho baseline đã biết
readlink -f /run/current-system
```

Nếu là **7.3.7**, chọn NixOS generation 5 trong boot menu (hoặc
`sudo nixos-rebuild boot --rollback`) rồi reboot. Kernel 7.3.6 là điều kiện
cần, chưa đủ: ở bước 2 phải dùng `--baseline`, không dùng `--minimal`.
Xem [KERNEL-7.3.7-REGRESSION.md](KERNEL-7.3.7-REGRESSION.md).

Sau đó:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb

# Không được có process cũ
./pipeline/run.sh --list
./debug/processes.sh
./debug/preflight.sh
lsusb -d 05ac: || echo "no Apple USB"

# Rule 70 nằm trong /run nên mất sau reboot; stage 10-dfu tự cài lại.
# Không cần sạc thêm.
```

Không chạy `tail`, `watch`, `journalctl -f` hay vòng `lsusb` trong lúc thử.

---

## 1. Đưa iPad vào DFU (một lần)

1. Cắm cáp USB vào đúng cổng đã boot Orchard trước đây.
2. Giữ **Power 10–15 s** cho iPad tắt hẳn.
3. Giữ **Power + Home ~10 s**.
4. Thả **Power**, vẫn giữ **Home ~5 s**.
5. Khi host thấy `05ac:1227`, thả Home.

Kiểm tra:

```sh
lsusb -d 05ac:1227
cat /sys/bus/usb/devices/1-1/serial
```

Phải thấy:

```text
CPID:8960 ... IBFL:1C ...
```

- `IBFL:1C` = DFU sạch, đúng để chạy.
- `IBFL:1D` / `05ac:1281` = Recovery; power cycle lại, **không chạy**.
- Không thấy thiết bị: kiểm tra cáp/cổng rồi làm lại bước 2–4.

---

## 2. Chạy một lệnh

```sh
./pipeline/run.sh --new-run --mode disk --profile baseline
# ảnh mặc định: out/ipad-work-arch-disk-v3.img (đã verify)
```

`--baseline` tái lập đúng 06:58, chia thành stage có checkpoint:

1. `00-preflight`: kiểm tra read-only host/kit/image; không chạm USB.
2. `10-dfu`: cài rule 70 nếu thiếu, stop `usbmuxd`, chờ `05ac:1227`.
3. `20-boot`: engine áp baseline — xóa MFI block cũ; **ép/kiểm tra**
   `drivers_autoprobe=1`; chạy một lần `rmmod apple_mfi_fastcharge` →
   `udevadm control --reload` → `udevadm trigger --subsystem-match=usb` →
   `sleep 1`. Không unbind MFI sau khi device re-enumerate; MFI được phép bind
   như baseline 06:58. Sau đó chạy **một** lần `launch --disk ... --busy-cpu
   --ibss --wait 0`, chờ `1014`.
4. `30-guest-verify`: chờ `cdc_ncm`, gán `172.16.42.2/30`, chờ SSH và xác nhận
   root `/dev/nbd*` trước baseline; đặt `BOOT_OK`.

`scripts/boot-ipad.sh` là wrapper nội bộ của `20-boot`; không chạy tay.

Trước khi launch, kiểm tra (read-only):

```sh
./debug/host.sh
./debug/image.sh
cat /sys/bus/usb/drivers_autoprobe    # phải là 1
lsmod | grep apple_mfi                # loaded/bound là bình thường ở baseline
```

Sau khi m1n1 lên (`05ac:1014`), kiểm tra gadget disk:

```sh
./debug/gadget.sh
./debug/net.sh
cat /sys/bus/usb/devices/1-2/bConfigurationValue   # phải là 1
lsusb -t
ip -br link | grep -E 'usb|enp'
ls -l /dev/ttyACM* 2>/dev/null
```

Nếu `bConfigurationValue` rỗng và các `1-2:*` có `driver=none`, gadget chưa
được cấu hình: guest NBD sẽ flap mỗi 0,5 s và không có `cdc_ncm`. Đó là dấu
hiệu `autoprobe=0`/`--minimal`; dùng `--baseline` (autoprobe=1) cho disk stage.
`30-guest-verify` sẽ không tự bind hộ; nó dừng và chỉ ra `debug/gadget.sh`.

Khi pipeline hỏi `Nhấn Enter khi đã sẵn sàng`, nhấn Enter. **Không rút cáp.**

`--minimal` là bản xấp xỉ autoprobe=0; nó đã fail trên 7.3.6 lúc 18:22, chỉ
dùng để so sánh, không dùng cho test baseline.

---

## 3. Log thành công trông như thế nào

```text
[gaster] Stage: RESET
[gaster] Stage: SETUP
[gaster] Stage: SPRAY
[gaster] Stage: PATCH
[gaster] ret: true
[orchard] USB now: Dfu at 1-1
[gaster] Now you can boot untrusted images.
[orchard] ibss: Sending the patched iBSS
[orchard] ibss: Sending the patched iBEC
[orchard] ibss: Starting m1n1
```

Log từng stage nằm ở `logs/pipeline/<run-id>/`; engine cũng ghi output và
Orchard log riêng. Kernel serial phải có `PWND:[gaster]`; thiếu dòng này thì
chưa phải pwned DFU, dù `PATCH ret: true`.

Sau `Starting m1n1`:

- `/dev/ttyACM*` xuất hiện (serial m1n1/Arch).
- USB chuyển sang `05ac:1014` khi kernel Arch lên.
- `usb0` có `172.16.42.1/30`; host có interface USB NCM.
- SSH: `ssh tablet@172.16.42.1` (hoặc login qua serial).

Kiểm tra nhẹ, không chạy vòng lặp:

```sh
ls -l /dev/ttyACM* 2>/dev/null
lsusb -d 05ac:
dmesg | tail -20
```

---

## 4. Nếu thất bại

Dừng ngay khi:

- hai lần `-110` / `unable to read config index 0 descriptor`;
- device drop hai lần;
- `exploit attempt 2` trở lên;
- 120 s không tiến triển;
- device `1281` mà không có `PWND:[gaster]`.

Dừng process:

```sh
./pipeline/run.sh --cleanup
```

Thu thập:

```sh
./debug/state.sh
./debug/logs.sh
ls -lt logs/pipeline/*/*.log | head -5
journalctl -k --since '5 minutes ago' --no-pager | grep -E 'usb|usbfs|firmware|reset|Pongo'
```

Gửi kèm:

- log stage trong `logs/pipeline/<run-id>/`
- `state/pipeline-state.env`
- đoạn kernel log ở trên.

**Không retry mù trong cùng phiên.** Nếu `--baseline` trên 7.3.6 vẫn `-110`,
đó là blocker device/USB path (không chỉ host kernel/autoprobe); chuyển sang
powered USB 2.0 hub, host khác, hoặc làm sạch cổng Lightning.

---

## 5. Baseline, minimal, đầy đủ

| | Baseline (dùng bây giờ) | Minimal (đối chứng) | Đầy đủ (chẩn đoán) |
|---|---|---|---|
| Mục đích | tái lập 06:58 | đo tác động autoprobe=0 | chẩn đoán khi baseline fail |
| Autoprobe | giữ 1 | 0 | 0 |
| MFI block | không | có | có |
| MFI sau re-enum | được bind | bị unbind | watcher unbind |
| Watchdog | không | không | USB 100 ms + kernel |
| Tail/log live | không | không | có |
| Replug tay | không kỳ vọng | không kỳ vọng | có cảnh báo |

> **18:37/18:56 (7.3.6, minimal):** `autoprobe=0` đạt PWND/m1n1 nhưng
> `05ac:1014` **chưa cấu hình** (`bConfigurationValue` rỗng) → NBD flap, không
> `cdc_ncm`. Vì vậy test kế tiếp là **baseline** (`autoprobe=1`) cho disk
> stage, không phải cable/hub vội.

Chỉ chuyển sang chế độ đầy đủ khi baseline đã qua PATCH và bạn cần chẩn đoán
tiếp:

```sh
./pipeline/run.sh --new-run --mode disk --profile baseline
```
