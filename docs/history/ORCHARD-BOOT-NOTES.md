# Ghi chú boot Orchard — iPad Air 1 (`j71`)

Cập nhật: 2026-12-05 14:56. Nguồn: log boot thành công `logs/launch-ibss.log`
(Orchard 0.3.16), các log thử ngày 2026-12-05, kernel log.

> **Cập nhật 19:10:** 7.3.7 là **false lead**; `-110` cũng có trên 7.3.6.
> Yếu tố quyết định là replug đúng nhịp. Sau m1n1, `05ac:1014` phải có
> `bConfigurationValue=1`; `autoprobe=0`/`--minimal` làm gadget chưa cấu hình
> → NBD flap. Dùng `--baseline`.
> [Chi tiết](KERNEL-7.3.7-REGRESSION.md)

> **Tài liệu đầy đủ nhất:** [`ORCHARD-REFERENCE-FLOW.md`](ORCHARD-REFERENCE-FLOW.md)
> — flow chuẩn, log từng attempt, root cause và quy trình lần tới.

## 1. Boot sequence đúng (bản đã chạy được)

```text
DFU 05ac:1227
→ gaster Stage RESET
→ Stage SETUP (won after ~450–500 attempts)
→ Stage SPRAY
→ device drop (USB now: no Apple device)
→ Orchard port reset monitor: waiting 10.0 s
→ device came back by itself after 0.1–0.3 s
→ gaster Stage PATCH
→ "Unplug and replug the device now (at least 2 times)"
→ "Now you can boot untrusted images"
→ gaster ended
→ ibss: Sending patched iBSS
→ Waiting for iBSS
→ Sending patched iBEC
→ Waiting for patched iBoot
→ Sending device tree
→ Sending trust cache
→ Sending m1n1
→ Starting m1n1
→ Linux + disk
```

Sau đó thiết bị chuyển sang Recovery `1281`/m1n1; host phục vụ disk và log
serial/USB NCM.

## 2. Điều kiện host trước khi launch

- Rule 70 cài đúng nguồn `scripts/orchard-rule.users`:

  ```sh
  sudo install -D -m 0644 scripts/orchard-rule.users \
    /run/udev/rules.d/70-orchard-installer.rules
  sudo udevadm control --reload-rules
  sudo udevadm trigger --action=add \
    --subsystem-match=usb --attr-match=idVendor=05ac
  ```

- `usbmuxd` inactive.
- Không cài rule 71 (rule này unbind MFI trong enumerate, làm mất interface
  `1-1:1.0` mà checkra1n cần).
- Device node phải writable bởi user hiện tại:

  ```text
  /dev/bus/usb/001/0XX  crw-rw---- ...  (có ACL/+)
  ```

  Preflight kiểm tra việc này; nếu fail, chạy lại `udevadm trigger`.

## 3. Khác biệt quan trọng: `--port-reset`

Các lần boot thành công dùng **mặc định 10 s**. Không truyền
`--port-reset 0`: flag này tắt monitor chờ/re-enumerate sau SPRAY/PATCH, dẫn
tới:

```text
device firmware changed
→ unable to read config index 0 descriptor/start: -110
→ device descriptor read/8: -110
```

Lệnh đúng:

```sh
./scripts/orchard-stable.sh launch \
  --disk /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img \
  --busy-cpu --ibss --wait 0 \
  --log logs/launch-offline-debug.log
```

## 4. Stage PATCH và replug

Gaster in:

```text
Unplug and replug the device now (at least 2 times)
```

Trong các lần thành công, Orchard port-reset monitor tự xử lý và log:

```text
USB port reset: not needed, the device came back by itself after 0.1–0.3 s
```

Nếu device đã sang **Recovery 1281** (`IBFL:1D`) mà gaster vẫn chạy/không in
`Now you can boot untrusted images`:

1. Rút cáp, đợi 2 s, cắm lại.
2. Lặp lại lần 2.
3. Không tắt nguồn, không dừng process trong lúc replug.

Gaster có limit 120 s. Nếu quá 120 s mà không có iBSS/`Now you can boot
untrusted images`, dừng; không retry mù.

## 5. Các lần thử ngày 2026-12-05

### 5.1 14:24 — `--disk`, không có run log

- iPad DFU `016`; preflight PASS; node `016` writable.
- Gaster mở `/dev/bus/usb/001/017`, device re-enumerate.
- 14:25:18 device sang **Recovery 1281**, serial `IBFL:1D`,
  `SRNM:[DLXLQ3CAF4YJ]` (đúng iPad).
- Gaster chạy tới timeout 120 s; user replug 14:26:54/14:27:09 sau timeout.
- Nguyên nhân: stock `launch --disk` không mở run log, nên **không có**
  port-reset watcher. Chi tiết `DISK-LAUNCH-LOG-FIX.md`.

### 5.2 14:43 — log bị xóa, hai launcher

- PATCH `ret: true` lúc 34,8 s và 215,0 s; device quay lại DFU 0,2 s rồi drop.
- Watcher đọc sai file (log deleted) nên không reset; gaster timeout.
- Log cứu được: `logs/orchard-reference-attempt-20261205-144346-recovered.log`.

### 5.3 14:50 — monitor chạy đúng, nhưng quá muộn

- PATCH `ret: true` lúc 8,2 s; device drop 8,6 s.
- Monitor chờ 10 s rồi reset cổng 3 lần (20,6 / 26,2 / 31,8 s); mỗi lần
  device quay lại **Recovery 1281**, không phải DFU.
- Gaster timeout 120,1 s. Log:
  `logs/orchard-reference-attempt-20261205-145044.log`.
- Kết luận: cửa sổ pwned DFU sau PATCH chỉ 0,1–0,3 s; port reset 10 s là
  quá muộn và tạo vòng Recovery.

## 6. Nếu phải thử lại

**Dùng một script duy nhất** để không thiếu bước:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./scripts/boot-ipad.sh
```

Script tự làm: rule 70, stop `usbmuxd`, chờ DFU, **block auto-load + unload/
unbind `apple_mfi_fastcharge`**, kiểm tra node/preflight, chống launcher
trùng, chạy Orchard một lần, in stage live.

Trước đó:

1. **Không cần sạc thêm để loại trừ pin**: Orchard boot thành công ở 20%,
   hiện tại 60%. Pin không phải nguyên nhân.
2. Power cycle iPad → DFU sạch `IBFL:1C`.
3. Chạy script trong terminal để nhập sudo một lần.
4. Tại `Stage: PATCH`, chuẩn bị cáp. Khi thấy `Unplug and replug`, chỉ có
   **~3 s** trước khi device thành Recovery: **rút cáp, giữ Home, cắm lại**,
   giữ Home ~5 s; lặp lần 2 nếu cần.
5. Nếu vẫn `1281`, dừng; không retry mù.

Script có `--setup-only` để chỉ setup + preflight, không launch:

```sh
./scripts/boot-ipad.sh --setup-only
```

## 7. Bằng chứng

- `logs/orchard-reference-success-20261204-142429.log` — flow thành công.
- `logs/orchard-reference-attempt-20261205-144346-recovered.log` — 14:43.
- `logs/orchard-reference-attempt-20261205-145044.log` — 14:50.
- `logs/orchard-disk-attempt-20261205-142447.out` — 14:24.
- `docs/ORCHARD-REFERENCE-FLOW.md` — tổng hợp đầy đủ.
- `docs/TEST-PLAN.md` mục 34.3–34.6.
- `docs/FAILURES.md` F31.
- `docs/REBOOT-NEXT-BOOT.md` — checklist sau reboot.
