# Orchard boot chain trên iPad Air 1 (j71 / A7)

Tài liệu này giải thích **chính xác chuỗi đã chạy trên máy này**, dựa trên:

- log cài đặt `logs/install-pty-20261204-065804.log`;
- Orchard 0.3.22: `routes.toml`, `methods.toml`, `devices/j71/device.toml`,
  `devices/j71/boot.json`, `docs/platforms-and-builds.md`,
  `docs/platforms/apple-armv7.md`;
- các lần DFU/launch thực tế.

Mục tiêu: đủ để tự build một userland/image mới, test trong RAM/QEMU trước,
và biết chính xác điểm nào có thể làm hỏng máy — cũng như điểm nào **không thể**
làm hỏng BootROM.

## 1. Tóm tắt một dòng

```text
Power+Home → DFU (05ac:1227)
  → gaster/checkm8 (chạy code trong BootROM)
  → patched iBSS → patched iBEC
  → Apple DeviceTree + trust cache
  → m1n1
  → Linux kernel + initramfs (RAM payload)
  → installer ghi GPT/boot/root
```

Sau khi cài, mỗi lần khởi động nguội lặp lại:

```text
DFU → checkm8 → patched iBSS/iBEC → m1n1 → đọc /boot → Linux installed
```

Đây là **tethered boot**: không có bước nào được ghi vĩnh viễn vào BootROM.
Tắt nguồn/pin cạn = phải làm lại từ DFU với host.

## 2. Vì sao bypass được: checkm8

- checkm8 là lỗi **BootROM** (use-after-free trong USB DFU) trên Apple A5–A11.
- Lỗi nằm trong ROM của SoC, **Apple không thể vá** trên các máy đã bán.
- Khai thác cho phép chạy code tùy ý trong DFU **trước khi** BootROM kiểm tra
  chữ ký của image tiếp theo. Trong log gaster:

```text
Stage: RESET
Stage: SETUP
Stage: SPRAY
Stage: PATCH
Now you can boot untrusted images.
```

- Trên máy này, `gaster` là implementation checkm8 được Orchard dùng. Log cho thấy
  `CPID: 0x8960` (A7) và `Now you can boot untrusted images`.
- Đây là bypass **tạm thời cho một lần boot**. Reset nguồn → BootROM trở lại trạng
  thái kiểm tra chữ ký; không có "jailbreak vĩnh viễn" cho boot chain.

### Vì sao vẫn cần DFU bằng tay?

- checkm8 chỉ vào được từ **DFU mode**, không phải từ Linux/iOS đang chạy.
- iPadOS đã bị xoá, nên không còn công cụ trong iOS để tự đưa máy vào DFU/recovery.
- A7 không có lệnh software nào reset thẳng vào DFU từ Linux.
- Vì vậy mỗi cold boot cần tổ hợp **Power + Home** (hoặc thiết bị cơ khí giả lập nút).

## 3. Chuỗi `ibss` đã dùng

Orchard có nhiều route. Với A7:

- `routes.toml` khai báo `ibss` **fit `s5l8960x`**, `ends = m1n1`.
- `devices/j71/device.toml` lại ưu tiên `methods = ["checkm8-pongo"]`,
  `entries = ["checkra1n"]` (checkra1n → PongoOS → m1n1).
- Trên host này, đường checkra1n/Pongo gặp lỗi USB (`Pongo did not appear`,
  `apple_mfi_fastcharge` timeout, cáp USB-C→Lightning). Vì vậy installer được
  chạy với `--ibss`, một route chính thức khác của Orchard, và nó chạy ổn định.

### 3.1 Chuỗi thực tế trong log

```text
[001.7] ✓ iPad Air (Wi-Fi) in DFU mode
[001.7] ibss: Preparing m1n1
[001.8] ibss: Preparing the patched iBoot
[001.9] ibss: Entering the boot ROM with gaster
[001.9] busy CPU: gaster on core 15, 15 cores kept busy until it ends
[001.9] Starting gaster, limit 120 s
[001.9] [gaster] CPID: 0x8960
[001.9] [gaster] Stage: RESET
[002.1] [gaster] Stage: SETUP
[006.0] [gaster] SETUP won after 605 attempts
[006.2] [gaster] Stage: SPRAY
[010.1] [gaster] Stage: PATCH
[010.4] [gaster] Unplug and replug the device now (at least 2 times)
[010.7] [gaster] Now you can boot untrusted images.
[010.8] gaster ended
[011.2] ibss: Sending the patched iBSS
[012.4] ibss: Waiting for the iBSS
[012.5] ibss: Sending the patched iBEC
[013.9] ibss: Waiting for the patched iBoot
[015.1] ibss: Sending the device tree
[015.2] ibss: Sending the trust cache
[015.2] ibss: Sending m1n1
[015.6] ibss: Starting m1n1
```

Sau đó installer chạy trong RAM payload:

```text
[020.2] Installing erases these partitions...
[020.2] ✕ BOOT  vfat  1 GB
[022.0] put kernel package: 14.4 MB in 0.8 s
[048.9] plan written; partitions {"boot":"/dev/asp0n1p1","root":"/dev/asp0n1p2"}
[119.7] finishing step kernel
[123.9] finishing step entry
[124.3] ✓ Omarchy A is starting
[180.1] ✓ Omarchy A is ready
```

### 3.2 Từng stage làm gì

| Stage | Nguồn | Vai trò |
|---|---|---|
| DFU | BootROM | Nhận USB, expose `05ac:1227`; chưa kiểm tra chữ ký cho image sắp gửi |
| gaster/checkm8 | Host | Khai thác BootROM, patch trạng thái cho phép image không ký |
| iBSS | Apple IPSW 12.5.8 16H88, đã patch | Stage 1 của iBoot; load và chạy iBEC |
| iBEC | Apple IPSW, đã patch | Stage 2; nhận DeviceTree, trust cache, m1n1; chuyển quyền cho m1n1 |
| DeviceTree | `DeviceTree.j71ap.im4p` từ IPSW | Apple ADT: mô tả phần cứng cho stage boot |
| trust cache | Orchard | Cho phép payload không nằm trong chuỗi ký của Apple |
| m1n1 | Orchard `m1n1.bin` | Bootloader/payload cho Apple SoC: init hardware, fixup DT, nạp Linux |
| Linux | Orchard kernel `apple-4k` + initramfs | Chạy installer hoặc hệ đã cài |

Các hash Apple trong `devices/j71/boot.json` (để đối chiếu khi tự build):

```text
iBSS:       2a417a04356b6345d8201d89fb643bcb3135fd2a59f4ff166ec4f05b7cc4de39
iBEC:       90d81ca5a9851f3e7574e2d57a31dc9bc84c1e20d634e19bf6a2b4313b6c3df0
DeviceTree: a32f01f6e440f7121ea749c9b0b1482dc92cc9dfc664717aab125656b2b5143d
IPSW:       8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
```

### 3.3 Patched iBSS/iBEC đến từ đâu?

- Orchard lấy **iBSS/iBEC/DeviceTree gốc từ IPSW 12.5.8 16H88** của chính board j71.
- Firmware recipe giải mã và patch các image này (theo `boot.json` + recipe) để bỏ
  kiểm tra chữ ký ở stage kế tiếp.
- Đây là lý do cần IPSW trong repo:
  `iPad_64bit_12.5.8_16H88_Restore.ipsw` (SHA-256 đã xác minh).
- Không có private key nào bị trích xuất; patch dựa trên lỗi checkm8 và các image
  Apple có sẵn trong IPSW của chính máy.

### 3.4 m1n1 nhận gì?

Trong log `clean-retry.log` / `watchdog.log`, payload được assemble bằng
`producers/assemble.py` với:

```text
--loader .../m1n1.bin
--dtb    .../s5l8960x-j71.dtb
--kernel .../Image.gz
--initramfs .../initramfs.cpio.gz
--bootargs console=tty0 loglevel=7 rdinit=/init
```

Tức là một `linux.bin` gồm m1n1 + kernel + initramfs + DTB. Với hệ đã cài,
m1n1 đọc boot entry từ `/boot` (FAT) thay vì nhận kernel từ host.

## 4. Boot hệ đã cài

### 4.1 Cold boot

```text
Tắt máy → cắm USB-A Lightning → Power+Home vào DFU
→ orchard launch --ibss
→ gaster/checkm8 → patched iBSS/iBEC → m1n1
→ m1n1 đọc /boot/loader/entries/*.conf
→ kernel + initramfs + DTB → Linux
```

- `orchard launch` không cần chạy installer; nó chỉ đưa m1n1 lên.
- m1n1 đọc bảng boot entry trên `/boot` giống bootloader của PC; entry mặc định là
  hệ cài sau cùng hoặc entry được set default.
- `orchard launch --list` liệt kê entry; `--entry ID` chọn một lần.
- Log/entry thực tế cần đọc trong RAM payload (xem `TEST-PLAN.md`), vì `/boot`
  root-only với user `tablet`.

### 4.2 Warm restart (không cần DFU)

Orchard có `orchard-warm-restart`:

- Chạy trong RAM payload, dùng `kexec` nạp kernel/initramfs từ `/boot` và nhảy
  thẳng sang kernel mới, **không qua DFU**.
- Refuse nếu NVMe controller đang đăng ký (không áp dụng: j71 dùng ANS `asp0n1`).
- Unload các module GPU/video/AOP (`powervr`, `apple_vxd`, `apple_aop`) trước khi nhảy.
- Dùng lại device tree đang chạy, thêm `linux,booted-from-kexec`.
- Đây là cách `scripts/reset-password-recovery.sh` quay lại Omarchy sau khi sửa
  `/etc/shadow`, tránh thêm một lần DFU.
- Warm restart **không** cứu được khi mất điện/pin cạn; lúc đó vẫn cần cold boot.

## 5. Vì sao tethered, và "brick" đến mức nào?

### 5.1 Tethered là gì?

- Không có stage nào được ghi vào BootROM/NAND để tự chạy khi bật máy.
- Mỗi cold boot cần host chạy checkm8 và gửi iBSS/iBEC/m1n1.
- Nếu không có host/cáp, máy dừng ở DFU/recovery, **không phải brick**.
- Pin cạn hoặc tắt nguồn = cần host. Đây là hạn chế cố hữu của checkm8 trên A7,
  không phải lỗi cài đặt.

### 5.2 Có brick được không?

- **BootROM/DFU luôn còn**: checkm8 chạy ở DFU, không phụ thuộc storage.
- Hỏng GPT/rootfs/boot = mất Linux/iPadOS, nhưng vẫn vào DFU và cài lại/restore được.
- Apple vẫn ký iOS 12.5.8 cho iPad4,1 tại thời điểm tài liệu này; nếu còn ký, có thể
  restore iPadOS bằng Finder/Apple Devices hoặc `idevicerestore`.
- Rủi ro thật sự: **mất dữ liệu** (full-disk erase), không phải chết máy.
- Không nên ghi đè BootROM/firmware Apple; Orchard không làm vậy. Chỉ ghi GPT,
  `/boot`, `/`.

### 5.3 Trước khi rewrite

- Backup dữ liệu người dùng (`/home/tablet`) và config ra host.
- Giữ IPSW + SHA-256 trong repo.
- Xác minh Apple còn ký iOS 12.5.8 trước khi restore.
- Test image mới trong QEMU/disk file và RAM payload trước khi ghi lên iPad.
- Giữ cáp + host + DFU combo sẵn sàng trong toàn bộ quá trình.

## 6. Lệnh & thành phần chính

### Cài full-disk (đã dùng)

```sh
orchard run hardware-check --device j71 --ibss --wait 300 --busy-cpu
# trong RAM payload: xoá GPT cũ, giữ GPT rỗng
orchard install "$INDEX" \
  --no-split --yes --ssh --wait 3600 --busy-cpu --ibss \
  --password-file secrets/password.txt \
  --pin-file secrets/pin.txt
orchard launch --ibss
```

`$INDEX` là release index của Omarchy A 0.4.8. Script tương ứng:
`scripts/install-full-reset.sh`, `scripts/ibss-install-pty.sh`.

### Boot lại

```sh
# tắt máy, giữ Power 3s, giữ thêm Home 10s, thả Power, giữ Home 5s
orchard launch --ibss
```

### RAM payload để sửa hệ thống

```sh
orchard run hardware-check --device j71 --ibss --wait 300 --busy-cpu
orchard shell            # hoặc orchard exec -- ...
```

Trong RAM payload, rootfs đã cài nằm ở `/dev/asp0n1p2`; `/boot` ở
`/dev/asp0n1p1`. Có thể mount, chroot, sửa `/etc/shadow`, cài package, rồi
`orchard-warm-restart` về hệ đã cài.

### Warm restart

```sh
mount -t vfat /dev/asp0n1p1 /mnt/boot
K=/mnt/boot/Image            # hoặc Image.gz
I=$(ls /mnt/boot/initramfs* | head -1)
C=$(sed -n 's/^options //p' /mnt/boot/loader/entries/*.conf | head -1)
/usr/sbin/orchard-warm-restart "$K" "$I" "$C"
```

## 7. Lỗi đã gặp và cách xử lý

| Triệu chứng | Nguyên nhân | Xử lý |
|---|---|---|
| `Pongo did not appear on USB` | Cáp USB-C→Lightning của Apple, hoặc `apple_mfi_fastcharge` timeout | Dùng cáp USB-A→Lightning; blacklist `apple_mfi_fastcharge`; reset USB port |
| gaster `exit 127` | Thiếu `libusb` trong `LD_LIBRARY_PATH` | `export LD_LIBRARY_PATH=/nix/store/...-libusb-1.0.29/lib` |
| `orchard devices` trống | iPad đang sleep/ngủ, USB NCM biến mất | Chạm màn hình/Home để đánh thức; giữ cáp |
| `sudo` sai mật khẩu | `secrets/password.txt` không khớp hash đã cài | RAM payload + `chpasswd` (xem `reset-password-recovery.sh`) |
| `powervr: error -ENODEV` | Mainline PowerVR không hỗ trợ G6430 | Chấp nhận software rendering; không có GPU desktop |
| touch error `-75`/`-71` | Controller Z2 lỗi frame, nhất là khi thiếu RAM | Giảm áp lực bộ nhớ; driver tự reset; theo dõi dmesg |
| `qs` lệch Qt 6.12.0/6.12.1 | Package Quickshell chưa rebuild | Tránh qs hoặc dùng image có quickshell rebuild |

## 8. Nguồn trong Orchard

- `routes.toml`: `ibss` route, fits `s5l8960x`, ends m1n1.
- `methods.toml`: `checkm8-pongo`, `ibss-m1n1`; j71 chọn `checkm8-pongo` mặc định.
- `devices/j71/device.toml`: CPID `0x8960`, board `0x10`, DTB `s5l8960x-j71`.
- `devices/j71/boot.json`: iBSS/iBEC/DeviceTree/IPSW hashes.
- `docs/platforms-and-builds.md`: mô tả checkm8 → Pongo → m1n1 và `ibss` route.
- `docs/platforms/apple-armv7.md`: mô tả iBSS/iBEC/DeviceTree/bootx cho A5–A6X
  (nguyên lý stage giống, nhưng A7 dùng m1n1 64-bit và Pongo).
- `boot/initramfs/recovery/orchard-warm-restart.c`: cơ chế kexec warm restart.
- Log thực tế: `logs/install-pty-20261204-065804.log`, `logs/clean-retry.log`,
  `logs/watchdog.log`.
