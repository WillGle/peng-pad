# Đánh giá đề xuất trong GOAL — 2026-12-04

Tài liệu này đánh giá [`GOAL.md`](GOAL.md) dựa trên baseline scout thật trên máy.
Mục tiêu: giữ hướng đúng, nhưng biến goal thành kế hoạch có cổng kiểm chứng và
không tự lừa mình về khả năng phần cứng.

## 1. Đánh giá tổng quan

**Hướng đúng, khoảng 8/10 về chiến lược; khoảng 5/10 về mức thực thi.**

Điểm cốt lõi — chấp nhận iPad là **thin client**, không cố chạy web app nặng local —
là chính xác và phù hợp với dữ liệu đo. Tuy nhiên goal đang:

- hứa "mini laptop" trong khi boot vẫn tethered, không camera, không USB host;
- gộp "Alpine/OpenRC" và "Arch minimal" như cùng một lựa chọn (Arch dùng systemd);
- đặt mục tiêu RAM < 300 MB dựa trên trạng thái đã kill app nhưng **swap còn 336 MB**
  (có thể là page cũ, chưa phải cold idle);
- chưa biến Wi-Fi, sạc, build environment thành **cổng bắt buộc**;
- chưa chứng minh remote GUI (Waypipe/FreeRDP) khả thi ở 1536×2048;
- mâu thuẫn giữa "GPU ngoài scope" và "exp_hw_support là cơ hội lớn nhất".

## 2. Điểm mạnh

1. **Đúng bản chất phần cứng:** 1 GB RAM, không GPU, simple framebuffer; thin client
   là con đường duy nhất để dùng thật.
2. **Có baseline đo, không suy đoán:** qs-off giảm 805→399 MB, swap 866→336 MB;
   CPU/RAM/storage/touch/audio đều pass.
3. **Giữ Orchard boot chain:** không viết lại m1n1/kernel/iBSS/iBEC; rủi ro brick thấp.
4. **Có phase và nguyên tắc an toàn:** test QEMU/disk/RAM payload trước khi flash.
5. **Rust chỉ ở userland**, không lạm dụng vào boot chain/browser/compositor.

## 3. Blocker cứng chưa được đóng

### 3.1 Wi-Fi / polkit

- Wi-Fi scan OK, nhưng connect thất bại:
  `Not authorized to control networking`.
- Đây là **polkit/NetworkManager**, không phải driver.
- Remote work phụ thuộc Wi-Fi; USB tether không phải laptop.
- **Cổng phase 1:** thêm rule polkit cho user `tablet` (hoặc cấu hình mạng bằng
  root), kết nối Wi-Fi, đo latency/throughput, SSH qua Wi-Fi.

### 3.2 Sạc / nguồn

- Pin 29%, `Discharging`; laptop USB fallback ~500 mA.
- Dưới tải: −1.7 A, 3.695 V; có lúc driver báo
  `battery outside the charging window`.
- **08:20 sau khi user cắm sạc:** vẫn `Discharging`, dòng ổn định **−97 mA**,
  voltage 3.789 V; −1.8 A chỉ là xung tức thời. Giảm đèn nền 2047→1024 không
  làm current dương (đo −176 mA, có thể nhiễu). Kết luận: sạc chưa tới iPad
  hoặc chỉ cấp fallback 500 mA; cần sạc trực tiếp vào iPad hoặc hub/dock có nguồn.
- **Cổng phase 1:** cắm sạc tường trực tiếp, xác nhận `status=Charging` và
  current dương; đo 1 h terminal/SSH và 1 h remote GUI; xác định net charge.
- Nếu không sạc được khi làm việc, "mini laptop" chỉ là máy dùng pin ngắn hạn.

### 3.3 Build environment — ĐÃ CHỨNG MINH 2026-12-04

- Docker trên host là x86_64, **không có binfmt arm64**: `docker run --platform
  linux/arm64` báo `exec format error`.
- Nhưng đã chứng minh được đường build không cần root/Podman/binfmt:
  1. `docker run --platform linux/amd64 alpine:3.24` + `apk --root ... --arch
     aarch64 --no-scripts --allow-untrusted` extract được package aarch64.
  2. `proot + qemu-aarch64` (Nix) chạy được binary aarch64:
     `proot -q qemu-aarch64 -R /tmp/opencode/aroot -b /nix/store:/nix/store -w / /bin/busybox uname -m`
     → **`aarch64`**.
- Ý nghĩa: có thể build rootfs Alpine aarch64 và chạy package script/config trên
  host x86_64, không cần binfmt. `--allow-untrusted` chỉ dùng cho thử nghiệm;
  build thật phải import Alpine keys.
- Việc còn lại: chứng minh `orchard.image.root_image`/`orchard build` hoặc thay
  bằng quy trình pack rootfs thủ công; nhưng blocker "không có môi trường build"
  đã được gỡ.

## 4. Giả định chưa chứng minh

### 4.0 Remote stack hiện có

- SSH server (dropbear) trên iPad hoạt động qua USB; đo 10 lần:
  handshake **127–144 ms**, ping USB **1.8–4.5 ms**.
- iPad **chưa có** `ssh`, `tmux`, `mosh` client → chưa chứng minh được remote
  stack đầy đủ. `scripts/post-recovery.sh` sẽ cài `openssh`, `tmux`, `mosh` sau
  khi reset password.
- Wi-Fi vẫn bị polkit; rule `61-tablet-network.rules` đã được thêm vào script
  recovery để mở `NetworkManager.network-control` cho user `tablet`.

### 4.1 Remote GUI

- Waypipe/FreeRDP/VNC ở 1536×2048 trên A7 + software compositor chưa được đo.
- Cần spike có thời hạn: SSH/tmux (chắc chắn OK) → Waypipe một app đơn giản →
  FreeRDP/VNC desktop.
- Tiêu chí tạm: gõ/scroll không lag rõ, CPU < 70%, không thrash; nếu không đạt,
  ghi rõ "GUI remote không khả thi, chỉ terminal".

### 4.2 GPU `exp_hw_support`

- `powervr` nhận A7 nhưng từ chối; parameter có thể bypass.
- Nếu lên được render node/GPU, toàn bộ bài toán hiệu năng thay đổi.
- Nếu fail/hang, quay lại software-only.
- **Đề xuất:** spike 30–60 phút trong RAM payload, có timebox; không sửa kernel
  persistent. Kết quả phải được ghi vào goal: "GPU dùng được/không".

## 5. Điểm cần sửa trong goal

### 5.1 Cách gọi

Đổi "mini laptop" thành **"tethered remote-work terminal"** (hoặc định nghĩa rõ:
laptop = luôn cắm sạc/tether, không phải máy độc lập). Các giới hạn:
- cold boot cần DFU + host;
- không camera, không USB host;
- pin/tải cao có thể vẫn xả;
- không video call local.

### 5.2 Distro

Không viết "Alpine (hoặc Arch minimal) + OpenRC" — Arch dùng systemd. Chọn một:

- **Alpine + OpenRC:** base nhỏ nhất, nhưng phải port script hardware (rotation,
  brightness, power, keyboard) và polkit/NetworkManager.
- **Arch minimal + systemd:** giữ script Omarchy, dễ hơn về hardware; systemd
  không phải thủ phạm chính (chỉ ~10 MB), qs mới là thủ phạm.

**Đề xuất:** không đặt "không systemd" làm mục tiêu cứng. Mục tiêu cứng là
**không Quickshell, tối thiểu service**. Chọn distro sau khi đo cold idle của
hai phương án hoặc sau khi đánh giá công sức port.

### 5.3 Metrics

- Dùng `MemAvailable`, `AnonPages`, `SwapUsed`, `SwapFree`, `kswapd0`, `vmstat`.
- `free used` gồm page cache và page cũ trong swap; 399 MB/336 MB chưa phải
  cold idle.
- Mục tiêu đề xuất:
  - cold idle: `AnonPages` < 220 MB, `SwapUsed` < 100 MB, `MemAvailable` > 550 MB;
  - idle CPU < 5%, không process `D`;
  - terminal/SSH: không swap thrash trong 10 phút.
- Đo trên **fresh boot** sau khi tắt qs, không phải sau khi kill app.

### 5.4 Phase

Thêm **Phase 1.5 — Remote stack gate** trước khi build image:

1. Fix polkit Wi-Fi; kết nối; đo latency/throughput.
2. Cắm sạc; đo power budget.
3. Cài `openssh`, `tmux`, `mosh`; test SSH/tmux.
4. Test Waypipe/FreeRDP/VNC (timebox).
5. Test warm restart; verify iPadOS signing; backup `/home`.
6. Test GPU `exp_hw_support` trong RAM payload (timebox).

Chỉ khi các cổng này pass mới build image.

### 5.5 Security

Thêm baseline:
- SSH key-only, không password auth ra ngoài;
- lock screen nhẹ (swaylock/gtklock) hoặc chấp nhận không lock;
- không lưu Wi-Fi password/secret trong repo;
- disk không mã hoá — ghi rõ rủi ro;
- firewall chỉ mở SSH khi cần.

## 6. Đề xuất tuyên bố goal rút gọn

> Biến iPad Air 1 thành **tethered remote-work terminal** tối giản: local chỉ chạy
> terminal/SSH/tmux + đọc sách/web nhẹ; GUI nặng chạy remote; image dựa trên
> Orchard kernel/boot, không Quickshell, tối thiểu service; mọi thay đổi test
> trong RAM/QEMU/disk trước khi flash. Không hứa laptop độc lập, không camera,
> không video call local.

## 7. Kết luận

- **Nên tiếp tục hướng này**, nhưng phải hạ kỳ vọng "laptop" và đóng 3 blocker
  trước khi build image.
- Việc đúng tiếp theo không phải viết Rust hay build distro, mà là:
  1. sạc + Wi-Fi polkit;
  2. remote stack proof-of-concept;
  3. GPU `exp_hw_support` spike;
  4. đo cold idle thật.
- Sau đó mới quyết định Alpine vs Arch minimal, và chỉ khi đó mới đầu tư Rust
  launcher/session.
