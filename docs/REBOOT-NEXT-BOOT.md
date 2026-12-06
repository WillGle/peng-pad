# Sau reboot — boot bằng pipeline có stage

Cập nhật: 2026-12-06. Chỉ dùng **một** entry point:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./pipeline/run.sh --list     # xem checkpoint/lock, không lấy lock
./pipeline/run.sh --status
```

## 1. Boot host-backed (không ghi NAND)

```sh
./pipeline/run.sh --new-run --mode disk --profile baseline
```

Ảnh mặc định là `out/ipad-work-arch-disk-v3.img` (đã verify). Muốn dùng ảnh
khác phải truyền `--image PATH` tường minh; pipeline không tự chọn low-memory.
Boot Orchard reference (hệ đã cài):

```sh
./pipeline/run.sh --new-run --mode reference --profile baseline
```

Các stage tự làm:

1. `00-preflight`: host/kit/image, chỉ đọc.
2. `10-dfu`: cài rule 70, stop `usbmuxd`, chờ đúng một `05ac:1227`.
3. `20-boot`: chạy engine **một lần**, chờ `05ac:1014`.
4. `30-guest-verify`: thêm `172.16.42.2/30`, chờ SSH, xác nhận root, baseline,
   đặt `BOOT_OK`.

`scripts/boot-ipad.sh` chỉ là wrapper nội bộ của stage `20-boot`; chạy tay sẽ
bị từ chối.

## 2. Thao tác vật lý khi stage 10 chờ DFU

1. Giữ **Power 10–15 s** cho iPad tắt hẳn.
2. Giữ **Power + Home ~10 s**.
3. Thả **Power**, giữ **Home ~5 s**.
4. Host thấy `05ac:1227` → thả Home.

Tại `Stage: PATCH`, chuẩn bị cáp. Khi thấy `Unplug and replug`, rút/cắm lại
trong ~15 s và giữ Home ~5 s. Không làm khi device đã thành `1281`.

Log từng stage: `logs/pipeline/<run-id>/<index>-<stage>-<HHMMSS>.log`;
checkpoint: `state/pipeline-state.env`.

## 3. Cài nội bộ (chỉ khi có uỷ quyền)

```sh
ALLOW_INTERNAL=1 ./pipeline/run.sh install
```

Cần `BOOT_OK=1`, `MODE=disk`, `ALLOW_INTERNAL=1` và gõ `ERASE` ở stage
`40-wipe`/`70-install`. `--yes`/`PIPELINE_ASSUME_YES` **không** bỏ `ERASE`.
Thứ tự: wipe `asp0n1` → poweroff → DFU lần hai → installer → boot installed →
verify.

## 4. Nếu pipeline dừng

- Không retry mù. Chạy `./debug/state.sh`, `./debug/logs.sh`, rồi script debug
  của stage trong `pipeline/stages.tsv`.
- Dừng engine và phục hồi host: `./pipeline/run.sh --cleanup`.
- Không chạy `orchard launch`, `systemd-run`, `watchdog.sh` hay
  `wait-and-*` song song. Các launcher legacy bị guard, chỉ chạy khi
  `ALLOW_LEGACY_AUTO=1` và có chủ đích.
- `MFI driver bound`: `./debug/dfu.sh`; engine baseline tự xử lý profile.
- Không thấy DFU: kiểm tra cáp/cổng, `lsusb -d 05ac:1227`, rồi power cycle.

## 5. Điểm dừng

Dừng ngay nếu:

- hai lần `-110` / `unable to read config descriptor`;
- device drop hai lần;
- `exploit attempt 2` trở lên;
- 120 s không tiến triển;
- device đã `1281` mà không có `PWND:[gaster]`.

Dừng bằng `./pipeline/run.sh --cleanup`; giữ log và checkpoint.

## 6. Ghi chú

- NBD timeout đã patch; blocker còn lại là USB re-enumeration sau checkm8.
- Pin không phải nguyên nhân: lần boot Orchard thành công chỉ 20%, hiện tại
  60%. Nếu MFI đã sạch mà vẫn lỗi, nghi host USB/xHCI hoặc timing sau PATCH.
- Chi tiết flow và log: `docs/ORCHARD-REFERENCE-FLOW.md`.
