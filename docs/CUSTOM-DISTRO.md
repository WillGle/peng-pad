# Custom distro — `ipad-work` (dự kiến)

Mục tiêu: image Linux tối giản cho iPad Air 1, tối ưu cho remote-work thin client.
**Giữ nguyên Orchard kernel/boot chain**; chỉ thay userland.

## 1. Vì sao không dùng Omarchy làm nền

Omarchy A 0.4.8 đã chứng minh boot chain và driver hoạt động, nhưng:

- Quickshell (`qs`) chiếm 180–295 MB RSS, 17–25% CPU idle, từng leak tới 1.3 GB swap.
- `quickshell` build cho Qt 6.12.0 nhưng image có Qt 6.12.1 → cảnh báo ABI, dễ crash.
- systemd + nhiều service + desktop shell không cần cho remote work.
- Firefox software WebRender đốt 75–120% CPU khi hiển thị, kể cả `about:blank`.

Giữ Omarchy để **đo và kiểm chứng**, không dùng làm sản phẩm cuối.

## 1.1 Fork trực tiếp hay viết mới?

**Kết luận: fork trực tiếp dễ hơn nhiều — nhưng fork đúng lớp.**

Orchard core (kernel, DTB, firmware recipe, m1n1/Pongo, recovery, installer) đã
chứng minh boot được trên j71. Không nên "xóa bớt" lớp này. Thứ cần thay là
**distro/userland**, nằm ở `omarchy-a` hoặc `minimal-linux`.

| Lớp | Fork? | Ghi chú |
|---|---|---|
| Orchard core | **Không** (dùng như dependency) | Kernel/boot/firmware; sửa chỉ khi cần driver/DT, rủi ro cao |
| Omarchy A | **Có, khuyến nghị** | Giữ hardware integration (labwc patch, rotation, power, audio, Wi-Fi/BT); xoá desktop shell |
| minimal-linux | **Có, nếu ưu tiên tối giản** | Alpine/OpenRC sạch; phải port script hardware từ Omarchy A |
| Viết từ đầu | Không | Công sức cao nhất, không có lợi ích so với fork |

### Vì sao fork Omarchy A dễ hơn

Omarchy A đã có sẵn những thứ khó nhất của j71:

- `labwc` + `wlroots0.20` bản Orchard (touch, rotated software compositing).
- `arch-ipad-scale-output`, `arch-ipad-rotate-output`, auto-brightness,
  `omarchy-powerd`, mute switch, keyboard ảo (wvkbd/wtype).
- Cấu hình Wi-Fi/BT/audio/UCM, zram, greetd, polkit/sudo.
- Quy trình build/release Orchard đã chạy.

Cái cần bỏ là **desktop shell và app nặng**, không phải hardware layer.

### Cái khó khi xoá

- `omarchy-a` là một **meta-package** (PKGBUILD trong `OrchardLinux/packages`),
  depends trực tiếp `quickshell`, `qt6-imageformats`, `omafox`, `omactivity`,
  `firefox`, `folio-touch`...
- Chỉ xoá dòng trong `system/packages.txt` không đủ: gói `omarchy-a` vẫn kéo
  dependencies, và các script overlay (`omarchy-powerd`, lock, Home button) gọi
  `omarchy-shell`/`qs`.
- Vì vậy nên tạo **meta-package mới** `ipad-work` (hoặc sửa PKGBUILD `omarchy-a`)
  với dependency tối thiểu, và thay các script gọi qs bằng phiên bản không qs
  (hoặc Rust session/launcher).

### Cái khó khi fork minimal-linux

- Không có gì để xoá — nhưng phải **thêm** labwc/seatd/greetd/NetworkManager/
  BlueZ/PipeWire và **port** các script xoay/brightness/power/keyboard từ Omarchy A.
- Ít rủi ro dependency hơn, nhưng nhiều việc tích hợp hơn.
- Phù hợp nếu mục tiêu là image < 150 MB RAM idle và chấp nhận tự viết script.

### Khuyến nghị thực tế

1. **Test in-place trên Omarchy hiện tại**: tắt qs, thay bằng foot/tmux, đo lại.
   Đây là cách nhanh nhất để biết chính xác cái gì có thể xoá mà không mất
   touch/rotation/audio.
2. **Fork `omarchy-a`** làm `ipad-work`; tạo meta-package tối giản; giữ overlay
   hardware; thay qs bằng session/launcher (Rust hoặc shell đơn giản).
3. Chỉ fork `minimal-linux` nếu sau bước 1 thấy Omarchy quá ràng buộc và chấp
   nhận port hardware scripts.

## 2. Nền đề xuất

### Phương án A — Alpine minimal (khuyến nghị)

Fork `OrchardLinux/minimal-linux`:

- Alpine 3.24, OpenRC, musl; base rất nhỏ.
- Đã có sẵn Orchard kernel/boot/firmware, installer, release format.
- `apk` nhẹ; package aarch64 đã kiểm tra có:
  `labwc`, `sway`, `cage`, `foot`, `firefox`, `epiphany`, `webkit2gtk-4.1`,
  `netsurf`, `mosh`, `tmux`, `waypipe`, `freerdp`, `tigervnc`, `zathura`,
  `mupdf`, `foliate`, `squeekboard`, `wvkbd`, `swaylock`, `seatd`, `greetd`,
  `pipewire`, `wireplumber`, `bluez`, `networkmanager`, `neovim`, `htop`.
- Không systemd/Quickshell → ít RAM/CPU hơn.
- Nhược điểm: một số package/edge case của Arch (Folio, Omarchy scripts) cần port;
  cần cấu hình OpenRC/seatd/pipewire thủ công.

### Phương án B — Arch ARM minimal

- Giữ `pacman`, kernel/module/firmware Orchard, bỏ Omarchy/Quickshell.
- Dễ dùng lại script `arch-ipad-*`, package Omarchy (Folio, zathura).
- Nhưng systemd + base Arch nặng hơn Alpine; dễ tái diễn rolling-update/Qt mismatch.
- Phù hợp nếu ưu tiên tương thích package hơn RAM.

### Phương án C — remaster Omarchy

- Mount rootfs đã cài, xoá qs/omarchy, thêm foot/tmux, giữ systemd.
- Nhanh nhất nhưng vẫn nặng; chỉ nên dùng để test ý tưởng, không phải image sạch.

**Khuyến nghị:** A (Alpine minimal) cho sản phẩm; B để so sánh/test package.

## 3. Kiến trúc userland

```text
OpenRC
 ├─ seatd                 (seat management cho labwc)
 ├─ dbus                  (NetworkManager, BlueZ, PipeWire)
 ├─ NetworkManager        (Wi-Fi + USB NCM)
 ├─ bluetoothd            (bàn phím/chuột/tai nghe)
 ├─ pipewire + wireplumber (loa/mic)
 ├─ greetd/autologin      (tùy chọn)
 └─ labwc (pixman)
      ├─ ipad-work-session   (Rust supervisor)
      ├─ ipad-work-launcher  (Rust Wayland layer-shell)
      ├─ foot + tmux + ssh + mosh
      ├─ zathura/mupdf + foliate/folio
      ├─ epiphany/surf (WebKit nhẹ)
      ├─ squeekboard/wvkbd
      ├─ swaylock (lock nhẹ)
      └─ waypipe/freerdp/tigervnc (remote GUI)
```

### Vì sao labwc

- Đã chạy trên j71 với touch/rotation; wlroots + pixman, không cần GPU.
- Nhẹ hơn GNOME/Phosh/Hyprland; có overview, keybind, output scale.
- Không tự viết compositor; giảm rủi ro.

### Vì sao Rust cho session/launcher

- Static binary, không Qt/QML runtime.
- Chỉ vẽ khi damage; idle CPU thấp.
- Kiểm soát memory, tránh leak kiểu Quickshell.
- Dùng:
  - `smithay-client-toolkit` (layer-shell, keyboard, touch)
  - `tiny-skia` hoặc `cairo-rs` (software render)
  - `cosmic-text`/`fontdue`
  - `zbus` (pin, NetworkManager, BlueZ, logind)
- **Không** dùng wgpu/Iced/egui mặc định vì cần GL/GPU.

## 4. Remote-work model

| Nhu cầu | Cách chạy |
|---|---|
| Terminal, git, neovim, build | SSH + tmux/mosh trên máy remote |
| Browser/IDE/chat nặng | Waypipe hoặc FreeRDP/VNC tới máy remote |
| Web nhẹ/docs | WebKit local (epiphany/surf) |
| EPUB/PDF | Folio / zathura / mupdf local |
| Audio call | PipeWire local; không camera |
| Video call | Không khả thi local; dùng điện thoại/thiết bị khác |

Mục tiêu không phải "chạy Slack local", mà là "mở Slack remote với độ trễ chấp nhận được".

## 5. Build và test

### 5.1 Build

1. Fork `minimal-linux` → `ipad-work`.
2. Sửa `system/install-base`:
   - thêm package Alpine;
   - tạo user/group cần thiết (seat, video, render, input, audio);
   - cấu hình OpenRC services;
   - copy config labwc/foot/squeekboard/pipewire/NetworkManager;
   - copy Rust static binaries.
3. `orchard build` với kernel/boot inputs của Orchard.
4. Tạo release + `install.sh`.

### 5.1.1 Build trên host x86_64 (đã chứng minh 2026-12-04)

Host không có binfmt arm64/Podman, nhưng có đường build không cần root:

```sh
# 1. Extract package aarch64 bằng apk x86_64 (thử nghiệm: --allow-untrusted)
docker run --rm --platform linux/amd64 -v /tmp/aroot:/tmp/aroot alpine:3.24 \
  sh -c 'apk add --root /tmp/aroot --initdb --arch aarch64 --no-scripts \
    --allow-untrusted --repository https://dl-cdn.alpinelinux.org/alpine/v3.24/main busybox'

# 2. Chạy binary aarch64 bằng proot + qemu (Nix)
nix shell nixpkgs#proot nixpkgs#qemu -c bash -lc \
  'proot -q qemu-aarch64 -R /tmp/aroot -b /nix/store:/nix/store -w / /bin/busybox uname -m'
# → aarch64
```

Dùng cách này để chạy `apk`/script cấu hình aarch64 trên host; `orchard build`
vẫn có thể cần Podman cho bước đóng gói, nên sẽ thay bằng quy trình pack thủ công
hoặc thêm bước `orchard.image.root_image` tương đương.

### 5.2 Test trước khi flash

- Build rootfs trong container/QEMU.
- `orchard install --disk` vào file image; mount/verify.
- Boot file image trong QEMU nếu khả thi.
- Test RAM payload/rootfs trên iPad nếu làm được.
- Chỉ flash khi `TEST-PLAN.md` phase 2 pass.

### 5.3 Flash

- Một DFU: `orchard install <index> --no-split --yes --ssh --ibss ...`.
- Giữ Omarchy release index + IPSW để rollback.

## 6. Mục tiêu hiệu năng

| Chỉ số | Mục tiêu |
|---|---|
| Base RAM idle | < 150 MB |
| Session + foot idle | < 300 MB |
| Swap idle | < 200 MB |
| CPU idle | < 5% |
| Launcher RSS | < 30 MB |
| Launcher CPU idle | < 1% |
| Cold boot DFU→SSH | < 2 phút |
| Terminal/SSH | mượt, không thrash |

Browser/WebKit sẽ được đo riêng; không hứa 60 fps.

## 7. Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Image không boot | Test QEMU/disk + RAM payload; giữ Omarchy index |
| Mất dữ liệu | Backup `/home`, `/etc`, secrets; full-disk đã được phép |
| Mất touch/rotation | Port script `arch-ipad-*`; test từng bước |
| Wi-Fi/BT không lên | Giữ NetworkManager/BlueZ; test trên hệ hiện tại trước |
| Audio không có | PipeWire + UCM; test loa/mic trước |
| Pin/tải cao | Đo idle/remote; tránh browser nặng local |
| Rust binary lỗi ABI | Static musl; test trên iPad trước khi đóng image |
| Rollback khó | Giữ IPSW + Apple signing; DFU luôn còn |

## 8. Thứ tự

1. Hoàn tất `TEST-PLAN.md` phase 1 trên Omarchy hiện tại.
2. Scaffold Rust session/launcher; test dưới labwc.
3. Fork minimal-linux; build image; test QEMU/disk.
4. Flash image; test hardware/remote.
5. Đo, tối ưu, đóng release.
