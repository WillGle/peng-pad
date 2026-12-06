# CODEX TASK — Phần còn lại (offline)

Bàn giao cho Codex phần **offline** còn lại. Không tương tác iPad/USB/DFU.
Nếu sandbox không truy cập được Docker socket, dừng và báo; không lách sandbox.

## Status 2026-12-05 12:20

- **P0 helper NBD: DONE** — cross-compile static AArch64 (không cần podman/
  binfmt), hash `3b28d7db…`, đã vào Orchard tools cache + `component.json`,
  backup bản cũ `6341b4ef…` trong `logs/arch-offline/nbd-helper/`.
- **P1 polkit: còn lại** — Codex có thể làm hoàn toàn offline.
- **P2 manifest/docs: một phần** — manifest đã có `disk_root.patched=true`,
  helper hash, debug image; cần cập nhật thêm nếu polkit đổi root.
- Full `build-tools` (podman + arm64 binfmt) không còn là blocker cho NBD.
- Không chạy DFU/checkm8; phần cứng vẫn ngoài phạm vi.

## 0. Trạng thái đã có

- Release offline: `/mnt/vault/dev/hardware-lab/build/arch-distro/out/releases/dev-20261205-ipad-work-arch3-offline/`
  - `root.ext4` SHA-256 `2d82d780…`, disk `3ccf22fe…`, p1 `0684c850…`.
  - `e2fsck -fn` rc=0; QEMU đạt multi-user; USB NCM veth + SSH banner OK.
- NBD patch đã áp vào source Orchard:
  `/home/will/.cache/orchard/recipes/nightly-20261203-38fb6b458ed2/boot/initramfs/recovery/orchard-disk-usb.c`
  (`NBD_ATTR_TIMEOUT=30` trong `kernel_attach()`).
- **Chưa** rebuild initramfs/tools và **chưa** đưa helper mới vào đường boot.
- Polkit rule thiếu `subject.local`/`subject.active`.
- iPad đang DFU/recovery; không chạy gì trên iPad.

## 1. P0 — rebuild helper + đưa vào cache

### 1.1 Kiểm tra môi trường

Host có:

- Docker server `29.9.3`, socket `/var/run/docker.sock`.
- Network ra `deb.debian.org` (HTTP 200).
- Source recipe: `/home/will/.cache/orchard/recipes/nightly-20261203-38fb6b458ed2`.
- Tool cache: `/home/will/.cache/orchard/components/tools-published/2104d5f76aea06088444d9b40e14e8ef945ad8a09b91f1e34cc8e7c9f469afbc/orchard-disk-usb`.

Codex sandbox có thể không thấy Docker socket. Kiểm tra bằng `docker info`.
Nếu fail: **dừng**, ghi lại lệnh cần chạy ngoài sandbox, không dùng
`--dangerously-bypass-approvals-and-sandbox`.

### 1.2 Build tools

```sh
cd /home/will/.cache/orchard/recipes/nightly-20261203-38fb6b458ed2/boot/initramfs/recovery
OMA_RECOVERY_TOOLS_WORK=/tmp/orchard-tools-arm64 ./build-tools --arch arm64
```

Script sẽ:

- tải và verify các archive theo `upstream.lock`;
- build image `localhost/orchard-hardware-recovery-tools:bookworm`;
- compile static tools, gồm `orchard-disk-usb`;
- ghi output vào `/tmp/orchard-tools-arm64/bin/`.

Kiểm tra:

```sh
sha256sum /tmp/orchard-tools-arm64/bin/orchard-disk-usb
readelf -h /tmp/orchard-tools-arm64/bin/orchard-disk-usb   # AArch64
file /tmp/orchard-tools-arm64/bin/orchard-disk-usb 2>/dev/null || true
```

Nếu `readelf` không có, dùng `objdump -f` hoặc `python3` đọc ELF header.

### 1.3 Đưa helper vào cache (có backup)

```sh
C=/home/will/.cache/orchard/components/tools-published/2104d5f76aea06088444d9b40e14e8ef945ad8a09b91f1e34cc8e7c9f469afbc/orchard-disk-usb
cp -a "$C" "$C.orig-$(date +%s)"
install -m 0755 /tmp/orchard-tools-arm64/bin/orchard-disk-usb "$C"
sha256sum "$C"
```

Ghi lại hash cũ/mới và đường dẫn backup. Nếu Orchard kiểm tra hash component
và từ chối, tạo component mới thay vì sửa đè; ghi rõ cách làm.

### 1.4 Xác minh helper được stage

Không cần iPad. Kiểm tra bằng một trong hai cách:

- chạy `orchard build --explain` / `orchard inputs --json` với `--tools`
  trỏ tới `/tmp/orchard-tools-arm64` và xem helper mới xuất hiện;
- hoặc chạy launcher với timeout ngắn khi **không có iPad**, rồi kiểm tra
  staging initramfs/disk-root có `/disk/orchard-disk-usb` hash mới; dừng trước
  khi DFU.

Không chạy lệnh nào làm thay đổi iPad.

## 2. P1 — polkit

File nguồn: `/mnt/vault/dev/hardware-lab/build/arch-distro/work/rootfs/etc/polkit-1/rules.d/49-ipad-work.rules`

Thêm đầu rule:

```js
if (!subject.local || !subject.active) return;
```

Sau đó:

- cập nhật cùng file trong release `root.ext4` (backup trước; dùng `debugfs -w`
  hoặc rebuild root);
- chạy kiểm tra tĩnh/`pkcheck` nếu có;
- nếu root thay đổi: tính lại SHA-256 `root.ext4`/disk, cập nhật
  `manifest.json` + `SHA256SUMS` của release;
- ghi rõ trong docs.

## 3. P2 — manifest/docs

Chỉ đặt `initramfs.initramfs_rebuilt=true` khi:

- helper mới thực sự nằm trong đường boot/staging sẽ dùng;
- đã ghi hash helper;
- đã xác minh bằng chứng (log build + hash + staging).

Cập nhật:

- `manifest.json`: `initramfs_rebuilt`, `helper_sha256`, `polkit_local_active_check`;
- `docs/TEST-PLAN.md`: mục kiểm thử mới;
- `goal.md`: checkpoint.

## 4. Non-goals

- Không chạy DFU/checkm8/gaster/checkra1n.
- Không boot thử trên iPad.
- Không ghi/flash bộ nhớ trong; không restore.
- Không đổi kernel/DTB/firmware/boot p1 nếu chưa được duyệt.
- Không nâng package ngoài pin.

## 5. Acceptance

- `orchard-disk-usb` mới là AArch64, static, build từ source đã patch;
- helper mới được stage/đường boot dùng, có hash và backup;
- polkit rule có `subject.local`/`subject.active`;
- manifest/docs khớp artifact;
- không có thay đổi nào lên iPad.

## 6. Nếu Docker bị chặn

Dừng và trả về:

1. lệnh `build-tools` cần chạy ngoài sandbox;
2. các archive/hash còn thiếu (nếu có);
3. phần đã hoàn tất (polkit, script, manifest) và phần chưa làm.

Người dùng sẽ chạy bước Docker trên host, rồi Codex tiếp tục verify.
