# RUNBOOK — Đưa `ipad-work` lên iPad Air 1 (`j71`)

> Start with the [current agent handoff](../AGENT-PROMPT-IPAD-BOOT.md) for the live-state checks and low-memory Arch image. This page preserves earlier experiments and procedures.

Phiên bản: 2026-12-05. Đây là quy trình chuẩn sau sự cố F31. Mục tiêu là boot
Linux **một cách có kiểm soát**, không ghi bộ nhớ trong, và dừng ngay khi đường
USB không ổn định.

## Handoff offline

[Patch NBD](../patches/orchard-nbd-timeout.patch) đã được áp vào source
`nightly-20261203-38fb6b458ed2`. Khi build ở môi trường có đủ input offline,
áp patch vào một checkout của commit
`38fb6b458ed2f7d41f23aa8278edbc44b39e2c01` bằng `patch -p1`.
Chuẩn bị image build recovery-tools Debian Bookworm cho arm64 và các archive
trong `boot/initramfs/recovery/upstream.lock` có SHA-256 tương ứng. Bản cache
hiện có helper đã publish, thiếu bộ archive nguồn và không truy cập được
Docker socket trong sandbox.

Chọn checkout đã patch qua `orchard build --data CHECKOUT --explain` cho
staging riêng, chỉ định platform `apple-4k` và bundle kernel/DTB/module
đã pin qua `--kernel-dir`. Kiểm tra build receipt đã chạy producer
`shared.tools` từ source đã patch. Từ bundle recovery-tools mới, dùng helper
aarch64 trong `/disk/orchard-disk-usb` của staging initramfs disk-root, với
các input initramfs khác lấy từ đúng phiên bản đã pin. Đóng gói initramfs
ra artifact riêng và đối chiếu hash của helper trong đó với bundle vừa
build. Việc đưa initramfs vào boot p1 cần phê duyệt riêng.

Image v3 offline chỉ tích hợp các thay đổi userland USB. Bằng chứng kiểm
thử nằm trong [TEST-PLAN.md](../TEST-PLAN.md).

## 0. Nguyên tắc bất biến

1. **Không ghi NAND.** Không `orchard install`, không DFU restore, không flash
   IPSW. Chỉ boot RAM + serve disk qua USB/NBD.
2. **iPad phải khỏe trước.** Pin >30% (tốt nhất >50%), đã sạc bằng củ tường,
   và người dùng xác nhận. iPadOS không còn; không dùng iPadOS làm điều kiện.
3. **Một lần thử = một lần chạy launcher.** Không retry mù, không chạy song
   song `checkra1n`/`gaster`.
4. **Dừng ở điểm dừng** (mục 5). Không cố thêm khi USB đã lỗi.
5. **Không dùng rule 71.** Rule này unbind MFI trong lúc enumerate, làm mất
   interface `1-1:1.0` và checkra1n không đọc được serial.
6. Mọi thay đổi phải được ghi vào `goal.md` + `docs/TEST-PLAN.md`.

## 1. Điều kiện tiên quyết trên iPad

- iPadOS đã mất; boot là **tethered** từ DFU. Không cần iPadOS.
- iPad đang ở DFU `05ac:1227`, `IBFL:1C` (hoặc Recovery `1281` để power cycle
  vào DFU).
- Pin >30% (tốt nhất >50%), đã sạc bằng củ tường.
- Cáp Lightning trực tiếp, không hub/dock.
- Người dùng biết force restart (Power + Home 10–15 s) và thao tác giữ Home
  khi replug tại PATCH.

Nếu iPad đang Recovery `1281`: power cycle rồi vào DFU; không chạy launcher
trên Recovery.

## 2. Preflight host

Chạy script read-only:

```sh
./pipeline/run.sh --list        # stage map + checkpoint + lock (chỉ đọc)
./pipeline/run.sh --status      # chi tiết hơn, vẫn chỉ đọc
./debug/preflight.sh            # preflight boot chỉ đọc
./debug/host.sh                 # kernel, autoprobe, MFI, rule, Orchard, image
```

Script kiểm tra: ảnh tồn tại, không process exploit cũ, không NBD/mount, rule
70 có, rule 71 không, `usbmuxd` inactive, trạng thái USB Apple, và **MFI driver
có đang bind vào `1227` không**. Script **không** chạy DFU, không sửa gì.
Trong chain, `00-preflight` kiểm tra host/kit/image; `10-dfu` mới cài rule 70
và stop `usbmuxd`.

Nếu script báo FAIL: sửa đúng mục đó rồi chạy lại. Không bỏ qua.

Cài rule 70 nếu thiếu (chỉ rule 70):

```sh
sudo install -D -m 0644 scripts/orchard-rule.users /run/udev/rules.d/70-orchard-installer.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --action=add --subsystem-match=usb --attr-match=idVendor=05ac
```

## 3. Chọn route

Mặc định: **`--ibss` (gaster)**. Lý do: route này đã pwn được device trước đó;
lỗi còn lại là re-enumerate USB sau checkm8.

Chỉ dùng `--checkra1n` khi:

- interface `1-1:1.0` tồn tại và đọc được `.../1-1:1.0/../serial`;
- không có rule 71;
- đã xác nhận MFI không chặn control transfer.

Nếu checkra1n trả `EACCES`, `-110`, hoặc device drop: dừng, không retry.

## 3.5 Cổng hardware (bắt buộc)

Chỉ chuyển sang mục 4 khi **tất cả** đúng:

- `manifest.json` của release offline có `disk_root.patched = true` và
  `disk_root.helper_sha256` khớp file helper trong Orchard tools cache
  (`/disk/orchard-disk-usb` được stage lúc `launch --disk`); hoặc
  `initramfs.initramfs_rebuilt = true` với release cũ;
- preflight PASS, không còn FAIL ở mục NBD gate;
- iPad đang DFU sạch, pin đủ, người dùng xác nhận.

Nếu chưa: chỉ chạy QEMU/offline. Boot hardware lúc này có thể lặp lại NBD stuck.

## 4. Một lần thử (sau khi mở cổng)

Chỉ dùng **một** entry point. `00-preflight` kiểm tra read-only; `10-dfu`
cài rule 70, stop `usbmuxd` và chờ đúng một `05ac:1227`; `20-boot` chạy engine
đúng một lần; `30-guest-verify` cấu hình NCM, chờ SSH, xác nhận root và đặt
`BOOT_OK`.

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb

# Xem checkpoint cũ trước (read-only)
./pipeline/run.sh --status

# Boot Orchard reference (không ghi NAND)
./pipeline/run.sh --new-run --mode reference --profile baseline

# Hoặc boot ảnh Arch/offline đã verify (không ghi NAND)
./pipeline/run.sh --new-run --mode disk --profile baseline
# ảnh mặc định: out/ipad-work-arch-disk-v3.img
# ảnh khác phải truyền --image PATH tường minh
```

`scripts/boot-ipad.sh` là wrapper nội bộ của stage `20-boot`; chạy tay sẽ bị
từ chối. Không chạy `orchard launch`, `systemd-run` hay watcher khác song song.

Sau khi pipeline in “waiting for DFU”, đưa iPad vào DFU đúng một lần:

1. Giữ Power 10–15 s cho tắt hẳn.
2. Giữ Power + Home ~10 s.
3. Thả Power, tiếp tục giữ Home ~5 s.
4. Host phải thấy `05ac:1227`, `IBFL:1C`.

Pipeline tự chạy tiếp. Log từng stage nằm ở
`logs/pipeline/<run-id>/<index>-<stage>-<HHMMSS>.log`; checkpoint ở
`state/pipeline-state.env`. Nếu device không tự quay lại sau PATCH, làm theo
hướng dẫn của stage: rút cáp, giữ Home, cắm lại, giữ Home ~5 s.

Không chạy `systemd-run`, `orchard launch`, `systemctl --user start
orchard-disk-*`, hay một watcher khác trong lúc pipeline đang chạy. Lock
`state/pipeline.lock` sẽ chặn entry point thứ hai, nhưng một tiến trình không
biết lock vẫn có thể tranh USB với launcher. Nếu cần chẩn đoán, dùng
`debug/*.sh` (chỉ đọc).

## 5. Điểm dừng (dừng ngay, không cố)

- Launcher in `exploit attempt 2` trở lên.
- Hai lần `-110` / `unable to read config index 0 descriptor`.
- Device drop khỏi USB hai lần.
- 120 giây không có tiến triển mới.
- Bất kỳ panic, màn hình lạ, hoặc iPad không phản hồi.

Dừng bằng đúng một lệnh (nó lấy lock, chỉ dừng launcher do pipeline start, rồi
restore autoprobe/MFI):

```sh
./pipeline/run.sh --cleanup
```

Sau đó thu thập bằng script chỉ đọc:

```sh
./debug/state.sh
./debug/logs.sh
./debug/usb.sh
```

Ghi lại log + trạng thái USB rồi báo cáo. **Không retry trong cùng phiên.**

## 6. Thành công trông như thế nào

- Serial log từ m1n1/`ttyGS0` xuất hiện.
- USB NCM lên (`cdc_ncm`/`cdc_ether` có `172.16.42.2/30`, không NO-CARRIER).
- SSH tới `172.16.42.1` được (hoặc serial getty).
- Sau đó mới chuyển sang `ipad-work-arch-disk-v3.img` (release).

Chỉ khi các bước trên đạt mới test tiếp: labwc/touch/OSK, PIN/lock,
rotation/brightness, audio, Wi-Fi/BT, cold boot 3/3, recovery 2/2.

## 7. Thất bại thì làm gì

1. Dừng launcher bằng `./pipeline/run.sh --cleanup`, rút cáp.
2. Force restart iPad (Power + Home 10–15 s) để thoát DFU.
3. Nếu không về: `docs/IPAD-RECOVERY.md` (sạc 30–60 phút, force restart,
   Finder/iTunes **Update**, không Restore).
4. Ghi F32 (hoặc nối F31) với log, thời điểm, trạng thái USB.
5. Chỉ thử lại sau khi host đã reset USB (reboot hoặc đổi cổng) và có xác nhận.

## 8. Mẫu báo cáo checkpoint

```text
Thời điểm:
Mục tiêu lần thử:
Route: ibss | checkra1n
Lệnh đã chạy:
Trạng thái iPad trước/sau:
USB trước/sau (lsusb, driver, interface):
Log liên quan (đường dẫn + trích đoạn):
Đã đạt:
Còn kẹt:
Rủi ro/việc không làm:
Việc tiếp theo + có cần người dùng xác nhận:
```

## 9. Tài liệu liên quan

- `docs/IPAD-RECOVERY.md` — khôi phục iPadOS, giữ dữ liệu.
- `docs/FAILURES.md` F31 — NBD stuck + checkm8/USB.
- `docs/TEST-PLAN.md` mục 33 — trạng thái v3.
- `/mnt/vault/dev/hardware-lab/build/arch-distro/out/releases/dev-20261205-ipad-work-arch3/` — manifest v3.
- `docs/AGENT-PROMPT-IPAD-BOOT.md` — prompt cho agent.
- `pipeline/README.md` — chuỗi stage, lock, checkpoint, install workflow.
- `debug/README.md` — từng script debug trả lời câu hỏi nào.
- `scripts/preflight-ipad-boot.sh` — kiểm tra read-only.
