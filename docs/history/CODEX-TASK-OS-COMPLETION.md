# CODEX TASK — Hoàn thiện `ipad-work` (offline)

Mục đích: bàn giao phần **hoàn thiện OS offline** cho Codex, tách khỏi phần
vận hành phần cứng. Codex không cần và không được tương tác với iPad.

## 1. Bối cảnh

- Dự án: `ipad-work`, Arch Linux ARM aarch64 cho tablet, dùng Orchard làm
  hardware layer (boot chain, kernel, DTB, firmware, GPU).
- Repo vận hành: `/mnt/vault/dev/hardware-lab/ipad-jb`.
- Build tree: `/mnt/vault/dev/hardware-lab/build/arch-distro`.
- Artifacts v3:
  - `/mnt/vault/dev/hardware-lab/build/arch-distro/out/root-v3.ext4`
  - `/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`
  - `.../ipad-work-arch-disk-v3-debug.img`
  - Manifest: `.../out/releases/dev-20261205-ipad-work-arch3/`
- Trạng thái: v3 build xong, `e2fsck -fn` clean, boot p1 byte-identical;
  touch/lock/waybar đã sửa; **chưa hardware-validated**.
- Hardware boot/DFU do người dùng thực hiện ngoài phạm vi task này.

## 2. Phạm vi

Chỉ làm việc offline trên rootfs, systemd, config, build script, test và docs.
Không chạy lệnh boot/flash, không ghi bộ nhớ trong, không thay đổi boot p1 nếu
chưa được duyệt.

## 3. Việc cần làm

### P0 — ổn định boot/IO

1. **NBD timeout tại attach**
   - File: `/home/will/.cache/orchard/recipes/nightly-20261203-38fb6b458ed2/boot/initramfs/recovery/orchard-disk-usb.c`
   - Thêm `NBD_ATTR_TIMEOUT=30` (uint64) trong `kernel_attach()` trước khi
     gửi `NBD_CMD_CONNECT`, để write lúc boot không kẹt vô hạn.
   - Nếu rebuild được initramfs/recipe offline: rebuild và ghi lại hash; nếu
     không, để patch + hướng dẫn build.
   - Ghi rõ trong docs rằng `nbd-timeout.service` hiện chạy sau
     `local-fs.target` nên không bảo vệ write lúc boot.

2. **USB NCM + serial userspace**
   - Audit `10-usb0.network`, `ConfigureWithoutCarrier=yes`, địa chỉ
     `172.16.42.1/30`, DHCP server, `sshd`, serial getty `ttyGS0`.
   - `systemd-analyze verify` cho các unit liên quan; kiểm tra xung đột
     systemd-networkd vs NetworkManager.
   - Đề xuất cấu hình tối thiểu để SSH lên được qua USB ngay sau boot.

3. **Build/manifest tái lập**
   - Script rebuild root ext4 + disk image từ rootfs source + boot p1, giữ
     UUID `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`, label `ipad-work`.
   - Sinh `SHA256SUMS`, `manifest.json`, `packages.txt`, `rootfs.json`.
   - `e2fsck -fn` clean; p1 byte-identical.

### P1 — desktop/config

4. Touch/OSK/lock/waybar: `bash -n`, shellcheck nếu có, kiểm tra
   `touch-output`, `rc.xml`, waybar 768 px, lock full-screen/hide bar.
5. PIN/lock/powerd: review service, quyền file, polkit.
6. Rotation/brightness/audio/Wi-Fi/BT: audit udev rule, polkit rule, UCM,
   PipeWire/WirePlumber, NetworkManager profile; ghi rõ phần nào cần test
   hardware.
7. QEMU aarch64 smoke test: boot rootfs tới multi-user nếu khả thi; lưu log.
   Nếu không boot được trong QEMU, ghi lý do và phần đã kiểm tra tĩnh.

### P2 — docs

8. Cập nhật `docs/ARCH-DISTRO.md`, `docs/TEST-PLAN.md`, `docs/FAILURES.md`
   với kết quả offline và phần còn cần hardware.

## 4. Non-goals

- Không tương tác iPad/USB/DFU; không chạy boot/exploit.
- Không ghi/flash bộ nhớ trong; không restore.
- Không nâng package ngoài pin đã có; không đổi kernel/DTB/firmware.
- Không sửa boot p1 nếu chưa được duyệt.

## 5. Acceptance criteria

- Patch NBD áp dụng sạch; build hoặc hướng dẫn build rõ ràng.
- `bash -n`/`systemd-analyze verify` pass cho các file đã sửa.
- `e2fsck -fn` clean; hash/manifest khớp artifact.
- QEMU smoke test có kết quả và log (pass hoặc fail có lý do).
- Không regression touch/lock/waybar.
- Diff rõ ràng, không đụng file ngoài phạm vi.

## 6. Deliverables

- Patch/branch + mô tả thay đổi.
- Log test trong `logs/`.
- Manifest/cập nhật hash.
- Docs đã cập nhật.
- Báo cáo ngắn: đã làm, đã test, còn cần hardware.

## 7. Prompt dán cho Codex

```text
Bạn nhận bàn giao dự án ipad-work: Arch Linux ARM aarch64 cho tablet,
dùng Orchard làm hardware layer. Nhiệm vụ của bạn là hoàn thiện và kiểm thử
OFFLINE image/rootfs; không tương tác với thiết bị phần cứng.

Repo: /mnt/vault/dev/hardware-lab/ipad-jb
Build tree: /mnt/vault/dev/hardware-lab/build/arch-distro
Đọc trước: docs/ARCH-DISTRO.md, docs/TEST-PLAN.md, docs/FAILURES.md,
docs/RUNBOOK-IPAD-BOOT.md, manifest v3 trong out/releases/.

Ưu tiên:
1. Patch /home/will/.cache/orchard/recipes/nightly-20261203-38fb6b458ed2/
   boot/initramfs/recovery/orchard-disk-usb.c để đặt NBD_ATTR_TIMEOUT=30
   trong kernel_attach(); rebuild initramfs nếu làm được offline, nếu không
   thì để patch + hướng dẫn.
2. Audit USB NCM/serial: 10-usb0.network, ConfigureWithoutCarrier, DHCP,
   sshd, serial getty ttyGS0; systemd-analyze verify.
3. Script rebuild root ext4 + disk image, giữ UUID/label, sinh manifest/hash,
   e2fsck -fn clean, p1 byte-identical.
4. Test tĩnh touch/OSK/lock/waybar/PIN/powerd, udev/polkit, audio/Wi-Fi/BT.
5. QEMU aarch64 smoke test tới multi-user nếu khả thi; lưu log.

Ràng buộc:
- Chỉ offline; không chạy lệnh boot/flash, không ghi bộ nhớ trong.
- Không đổi kernel/DTB/firmware/boot p1 nếu chưa được duyệt.
- Không nâng package ngoài pin hiện có.
- Mọi thay đổi phải có diff, test log và cập nhật docs.

Bắt đầu bằng việc đọc repo, liệt kê kế hoạch 5–8 bước và xin xác nhận trước
khi sửa file.
```
