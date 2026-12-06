# `launch --disk` mất run log và port-reset monitor — fix 2026-12-05

## Kết luận ngắn

Orchard 0.3.16 stock có một lỗi đường `launch --disk`: hàm `disk_launch::launch`
gọi thẳng `run()` mà **không khởi động run log**. Vì vậy:

- `--log FILE` bị bỏ qua hoàn toàn ở đường `--disk`.
- `ibss::start` chỉ khởi động `replug::Watcher` khi
  `orchard_cache::runlog::path()` là `Some`. Không có run log ⇒ **không có
  USB port-reset monitor**.
- Output của gaster (`Stage: RESET/SETUP/SPRAY/PATCH`,
  `Unplug and replug ...`) bị `tool::reply` đọc vào một pipe rồi bỏ đi vì
  run log chưa mở. Terminal chỉ còn các dòng `ibss:`.

Đây là lỗi code path, không phải cáp/cổng/người dùng.

## Timeline attempt 14:24–14:27

| Thời điểm | Sự kiện |
|---|---|
| 14:24:47 | gaster mở `/dev/bus/usb/001/017`, bắt đầu pwn |
| 14:24:56 | kernel reset cổng 1 |
| 14:24:59 | `USB disconnect, device number 16` |
| 14:25:00 | re-enum device 17, vẫn `1227` |
| 14:25:15 | kernel reset cổng 1 lần nữa |
| 14:25:18 | device 18 xuất hiện là **Recovery `1281`**, `IBFL:1D` |
| 14:26:47 | gaster hết limit 120 s, Orchard dừng tool |
| 14:26:54 | user replug lần 1 → device 19, vẫn `1281` |
| 14:27:09 | user replug lần 2 → device 20, vẫn `1281` |

Hai lần replug **sau** timeout 11–22 s, và lúc đó iPad đã ở Recovery `1281`,
không còn là DFU `1227`. Replug một device đang Recovery chỉ re-enumerate
Recovery; gaster đang chờ `1227` nên không thể bắt được.

Việc kernel tự reset cổng là do USB core xử lý lỗi enumerate, không phải
Orchard port-reset monitor (monitor không chạy vì thiếu run log).

## Bằng chứng

Stock binary:

```sh
/home/will/.local/bin/orchard launch \
  --disk /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img \
  --list --log /tmp/opencode/stock-disk-log.log
```

Kết quả: file `/tmp/opencode/stock-disk-log.log` **không được tạo**.

Bản build sửa:

```sh
/tmp/opencode/orchard-2cc/target/release/orchard launch \
  --disk /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img \
  --list --log /tmp/opencode/test-disk-log.log
```

Kết quả: file log được tạo, có dòng
`[000.0] [orchard] Run log, 2026-12-05 ..., orchard 0.3.15`.

## Bản build sửa

- Nguồn: `OrchardLinux/tools` commit `2cc109fa3ad7` (đúng commit của binary
  Orchard 0.3.16 đang dùng).
- Sửa 1: `crates/cli/src/commands/disk_launch.rs` — `launch()` khởi động run
  log (`--log` nếu có, else log mặc định trong cache) và
  `capture_stderr(true)` trước khi chạy.
- Sửa 2: `crates/runtime/src/usb_access.rs` — rule path đổi từ `/etc/udev/...`
  sang `/run/udev/...` cho khớp host NixOS.
- Binary: `/home/will/.local/bin/orchard-disklog`
- SHA-256: `beb8d7a1c4c3f9d67d89fdbf46b8fd583627db41d5c4f82bcab89ae91e73d939`
- Build worktree: `/tmp/opencode/orchard-2cc`

Dùng binary này mà **không** thay binary stock:

```sh
ORCHARD_PATCHED=/home/will/.local/bin/orchard-disklog \
  ./scripts/orchard-stable.sh launch ...
```

`orchard-stable.sh` thấy bản `orchard-disklog` mới hơn `orchard` nên không
patch đè.

## Lần thử tới

1. Power cycle iPad thật sạch:
   - Giữ Power 10–15 s cho tắt hẳn.
   - Giữ Power + Home ~10 s.
   - Thả Power, giữ Home ~5 s.
   - Host phải thấy `05ac:1227`, serial `IBFL:1C` (không phải `1D`).
2. Preflight PASS, rule 70 còn, `usbmuxd` inactive, node writable.
3. Xóa log cũ và chạy **một lần**:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
rm -f logs/launch-disklog.log

ORCHARD_PATCHED=/home/will/.local/bin/orchard-disklog \
  ./scripts/orchard-stable.sh launch \
    --disk /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-offline-debug.img \
    --busy-cpu --ibss --wait 0 \
    --log logs/launch-disklog.log
```

4. Mở terminal thứ hai, theo dõi **live**:

```sh
tail -F logs/launch-disklog.log
```

5. Khi thấy đúng dòng:

```text
[gaster] Stage: PATCH
[gaster] Unplug and replug the device now (at least 2 times)
```

thì rút/cắm cáp **hai lần ngay lập tức** (mỗi lần cách ~2 s), trước khi
gaster chạm 120 s. Không tắt nguồn, không dừng process.

6. Kỳ vọng tiếp theo:

```text
[gaster] ret: true
[gaster] Now you can boot untrusted images.
[orchard] gaster ended
[orchard] ibss: Sending the patched iBSS
...
```

7. Điểm dừng: hai lần `-110`, device drop hai lần, `exploit attempt 2`, hoặc
   120 s không tiến triển. Dừng, không retry trong cùng phiên.

## Ghi chú

- Không dùng `--port-reset 0`; với bản sửa, monitor 10 s đã thực sự chạy.
- Nếu device lại sang `1281` trước khi có `Stage: PATCH`, coi là PATCH/DFU
  failure; power cycle lại, không replug trong Recovery.
- `auto-boot` hiện là `true`; đó là bình thường cho đường recovery, nhưng nếu
  device rời DFU thì iBoot sẽ vào Recovery thay vì đứng yên. Vì vậy cần DFU
  sạch `IBFL:1C` trước khi launch.
