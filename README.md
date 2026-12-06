# iPad Air 1 / iPad mini 2 — Linux (Omarchy A) runbook

> Start with the [current agent handoff](docs/AGENT-PROMPT-IPAD-BOOT.md) for the live-state checks and low-memory Arch image. This page preserves earlier experiments and procedures.

> **2026-12-04 22:00 — hướng hiện tại**: distro **Arch tự phát triển**
> (`ipad-work`), giữ Orchard boot chain/kernel/DTB/firmware/GPU làm dependency.
> Image đầu tiên: `build/arch-distro/out/ipad-work-arch-disk-v3.img`; kế hoạch và
> trạng thái ở [`docs/ARCH-DISTRO.md`](docs/ARCH-DISTRO.md). Phần Omarchy A
> bên dưới là runbook cũ/fallback, không phải đích cuối.

Mục tiêu hiện tại: biến iPad Air 1 thành **remote-work thin client** — Linux thật,
session tối giản, terminal/SSH/tmux là chính, GUI nặng chạy remote; tự build image
tối giản dựa trên Orchard kernel/boot chain, dùng Rust cho userland nếu giảm overhead.
Chi tiết và tiêu chí "hoàn thành": [`docs/GOAL.md`](docs/GOAL.md).

Bối cảnh: máy đang chạy **Omarchy A 0.4.8** của OrchardLinux — Arch Linux ARM +
desktop Omarchy, kernel `7.3.0-rc1-orchard-apple-4k`, cài trực tiếp lên flash qua
checkm8/PongoOS/m1n1. Bản Omarchy này là **phase 1/reader-first**, không phải đích
cuối; nó dùng để đo giới hạn phần cứng và kiểm chứng boot chain trước khi thay
userland.

## Chạy hiện tại (2026-12-06)

Boot và cài nội bộ dùng **một** entry point, một lock và một checkpoint.
Mỗi stage một trách nhiệm; debug là các script chỉ đọc.

```sh
./pipeline/run.sh --list            # cả hai workflow + checkpoint + lock
./pipeline/run.sh --status          # chi tiết hơn, vẫn chỉ đọc
./pipeline/run.sh                   # boot: resume từ checkpoint

./pipeline/run.sh --new-run --mode reference --profile baseline
./pipeline/run.sh --new-run --mode disk --profile baseline
# ảnh disk mặc định là out/ipad-work-arch-disk-v3.img đã verify

ALLOW_INTERNAL=1 ./pipeline/run.sh install   # 40-wipe .. 90-verify
./pipeline/run.sh --cleanup         # dừng engine của pipeline, restore host

./debug/state.sh                    # checkpoint, gate, lock, host state
./debug/all.sh                      # toàn bộ check read-only
```

`scripts/boot-ipad.sh` chỉ là wrapper nội bộ cho stage `20-boot`; chạy tay
sẽ bị từ chối. Không còn `scripts/install/` và không có entry point thứ hai.
Chi tiết: [pipeline/README.md](pipeline/README.md) và
[debug/README.md](debug/README.md). Các mục full-reset/dual-boot bên dưới là
lịch sử; không dùng `scripts/install-full-reset.sh` (đã bị guard là chưa
kiểm chứng).

## Trạng thái hiện tại (2026-12-04)

Đã làm được:

- Xác minh IPSW trong thư mục này là bản Apple chính thức:
  - `iPad_64bit_12.5.8_16H88_Restore.ipsw`
  - SHA-256: `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3`
  - Khớp SHA-256 và `Content-Length` của Apple/ipsw.me.
  - Apple vẫn đang ký (signed) iOS 12.5.8 cho `iPad4,1`…`iPad4,6` tại thời điểm này,
    nên có thể restore lại iPadOS nếu cần.
- Cài `orchard` 0.3.16 (`~/.local/bin/orchard`), `usbmuxd` đã có trên PATH.
- Xác nhận board hỗ trợ: `j71`, `j72`, `j73`, `j85`, `j86`, `j87` (A7, apple-4k).
- Viết sẵn script preflight / fetch cache / cài full-disk.

**Trạng thái mới:** iPad đã được cắm và nhận đúng:

```text
normal  1-1  iPad  j71  5b42bbeff90   iPad Air (Wi-Fi)
```

Installer full-reset đang chạy nền và dừng ở bước chờ DFU. Đây là điểm chặn duy nhất:
iPad stock không thể vào DFU bằng phần mềm (checkm8 là lỗi BootROM), nên cần một lần
bấm giữ **Home + Power** (hoặc thiết bị giả lập nút). Sau khi vào DFU, phần còn lại
được script tự chạy.

Phần cứng/OS đã kiểm tra: iPad Air Wi-Fi, board `j71`, ECID `5b42bbeff90`. Trước khi
DFU, iPad cần được mở khoá; nếu hiện hộp thoại **Trust This Computer** thì bấm Trust.

### Cáp Lightning — bắt buộc

Orchard nói rõ: **cáp Apple USB-C → Lightning không được hỗ trợ**. Triệu chứng đúng
như lần chạy vừa rồi: checkm8 báo Checkmate, checkra1n báo "Booting PongoOS...",
rồi Pongo không xuất hiện trên USB (`error: Pongo did not appear on USB`).

Dùng **USB-A → Lightning**, hoặc một cáp USB-C → Lightning không phải của Apple.
Sau khi đổi cáp, cắm lại iPad và chạy lại `install-full-reset.sh`; không cần làm lại
DFU nếu iPad vẫn đang ở DFU/Pongo.

### Nếu vẫn "Pongo did not appear on USB"

Kiểm tra driver `apple_mfi_fastcharge` — driver này bind vào mọi thiết bị Apple và có
thể làm USB control transfer timeout/disconnect giữa checkm8 và PongoOS. Trên máy này
đã thấy đúng hiện tượng đó trong `journalctl -k`:

```text
apple-mfi-fastcharge 1-1: usbfs: USBDEVFS_CONTROL failed ... ret -110
apple-mfi-fastcharge 1-1: USB disconnect
```

Đã xử lý bằng:

```sh
sudo sh -c 'mkdir -p /run/modprobe.d
  printf "%s\n" "install apple_mfi_fastcharge /bin/false" \
                "blacklist apple_mfi_fastcharge" \
    > /run/modprobe.d/99-block-apple-mfi.conf
  modprobe -r apple_mfi_fastcharge'
```

Sau đó `lsmod | grep apple_mfi` phải rỗng. Cắm lại iPad, vào DFU, rồi chạy lại
installer. Nếu vẫn lỗi, dùng `scripts/setup-udev.sh` để bảo đảm quyền reset port.

## Reader-first — phase 1, dùng để đo và kiểm chứng (không phải goal cuối)

Omarchy A 0.4.8 đã có sẵn:

- **Folio** (`folio`, bản touch của Foliate) — EPUB, thư viện, từ điển, ghi chú.
- **Firefox 161** — duyệt web; cần tinh chỉnh vì máy chỉ có 1 GB RAM và không có GPU.
- **labwc** + shell Quickshell, bàn phím ảo `omarchy-keyboard`, xoay màn hình,
  auto-brightness, Wi-Fi, Bluetooth, loa/mic.

`scripts/reader-setup.sh` (chạy trên iPad sau khi cài) bổ sung:

- zram 512 MB–1 GB + swappiness cho 1 GB RAM.
- `zathura` + `zathura-pdf-mupdf` cho PDF; Folio làm mặc định EPUB.
- Font đọc Noto/DejaVu/Liberation.
- Firefox profile `reader`: software rendering, 1 content process, touch density,
  reader mode sepia, uBlock Origin, homepage là dashboard đọc sách.
- Dashboard `~/reader-home/index.html`: Standard Ebooks, Gutenberg, Wikipedia,
  Open Library, Hacker News, BBC, ô tìm kiếm.
- Night light `wlsunset` (nếu panel hỗ trợ gamma).

Đây là hướng "Reader nhưng mạnh hơn": màn 1536×2048, EPUB/PDF, web thật, bàn phím ảo,
pin và Wi-Fi; giới hạn là 1 GB RAM nên nên mở 1–2 tab và dùng reader mode.

## Thiết bị hỗ trợ

IPSW này chỉ chứa 6 model (không phải iPad mini 3 — bản Touch ID dùng IPSW khác):

| Model | Board | Tên |
|---|---|---|
| iPad4,1 | j71 | iPad Air 1 Wi-Fi |
| iPad4,2 | j72 | iPad Air 1 Cellular |
| iPad4,3 | j73 | iPad Air 1 China |
| iPad4,4 | j85 | iPad mini 2 Wi-Fi |
| iPad4,5 | j86 | iPad mini 2 Cellular |
| iPad4,6 | j87 | iPad mini 2 China |

Tất cả đều là A7 `S5L8960X`, checkm8-vulnerable.

## Phương án

### A. Full reset — Linux chiếm toàn bộ đĩa (khuyến nghị, đã được phép)

Xoá iPadOS, chia lại GPT trống, cài Omarchy A vào toàn bộ flash. Không cần resize APFS.
Đổi lại: mỗi lần khởi động phải cắm máy tính và chạy `orchard launch` (tethered boot).

### B. Dual boot — giữ iPadOS

Dùng Resize APFS (checkra1n cho iOS 12) để thu nhỏ container APFS, rồi cài Linux bên cạnh.
Cần ≥ 9 GiB trống ngoài iPadOS; trên bản 16 GB thường không đủ. Phải thao tác trong app
Resize APFS trên iPad.

## Chuẩn bị host (đã xong)

```sh
export PATH="$HOME/.local/bin:$PATH"
orchard --version
orchard doctor
```

`orchard doctor` có thể báo thiếu `70-orchard-installer.rules`, nhưng trên máy này đã có
`/run/udev/rules.d/99-libirecovery.rules` cấp `MODE=0666` cho toàn bộ USB `05ac:*`, và
`/etc/udev/rules.d/99-local.rules` đưa `05ac:*` vào group `usbmux`. Đủ quyền USB cho
DFU/Pongo.

Nếu muốn cài rule chuẩn của Orchard trên NixOS (cần quyền root), thêm vào
`configuration.nix` rồi rebuild:

```nix
services.udev.extraRules = ''
  SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", MODE="0666", TAG+="uaccess"
'';
```

## Chạy khi iPad đã được cắm

Các lệnh dưới đây là lịch sử. Cách hiện tại là `./pipeline/run.sh --status` rồi
`./pipeline/run.sh --new-run ...`; `./scripts/preflight-ipad-boot.sh` vẫn dùng
được như check read-only. `./scripts/fetch-cache.sh` vẫn dùng để tải artifact.

```sh
./pipeline/run.sh --status
./debug/preflight.sh
./debug/host.sh
```

Tải trước toàn bộ artifact vào cache Orchard (không cần iPad):

```sh
./scripts/fetch-cache.sh
```

### Full reset (lịch sử, không dùng)

`scripts/install-full-reset.sh` chưa từng chạy xong và đã bị guard. Dùng
`ALLOW_INTERNAL=1 ./pipeline/run.sh install` theo
[docs/INSTALL-INTERNAL-SAFE.md](docs/INSTALL-INTERNAL-SAFE.md).

## Tổ hợp DFU cho iPad Air 1 / iPad mini 2

1. Tắt iPad, cắm cáp USB dữ liệu vào máy tính (không dùng cáp USB-C → Lightning của Apple).
2. Giữ **Power** 3 giây.
3. Vẫn giữ Power, giữ thêm **Home** 10 giây.
4. Thả Power, vẫn giữ Home thêm 5 giây.
5. Màn hình phải đen hoàn toàn; máy tính thấy `05ac:1227` (DFU).

`orchard run/install/launch` sẽ in lại các bước và chờ. Nếu iPad đang chạy iPadOS,
`orchard dfu enter` có thể đưa từ iOS → recovery trước, nhưng đoạn cuối vẫn cần nút.

## Sau khi cài

- SSH qua USB: `ssh tablet@172.16.42.1` (khi hệ thống đã chạy).
- SSH qua Wi-Fi: dùng IP iPad, user `tablet`.
- Boot lại sau khi tắt: cắm USB, vào DFU, `./pipeline/run.sh --new-run --mode reference`.
- Nếu mất/không muốn Linux: restore iPadOS 12.5.8 bằng IPSW trong thư mục này
  (`idevicerestore`/Finder/Apple Devices) khi Apple còn ký; sau đó cài lại từ đầu.

## Hạn chế đã biết trên A7

- GPU desktop: **không** (desktop chạy CPU; UI sẽ không mượt như iPad 6).
- Camera: không.
- USB host: không.
- Boot: tethered (cần máy tính mỗi lần khởi động nguội).
- Dữ liệu Linux không mã hoá.
- Touch/Wi-Fi/Bluetooth/loa/mic/ pin/sạc/suspend: đã được test working trên j71/j85.

## Nguồn

- https://github.com/OrchardLinux/omarchy-a (release v0.4.8)
- https://github.com/OrchardLinux/orchard (hỗ trợ A7, tài liệu remove-ios)
- https://github.com/OrchardLinux/resize-apfs
- https://ipadlinux.org/
