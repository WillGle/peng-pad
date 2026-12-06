# Quyết định: tối ưu Orchard hay viết distro/boot mới?

Cập nhật: 2026-12-04, sau khi GPU PowerVR A7 chạy được trên J71.

## Kết luận ngắn

1. **Tối ưu Orchard/Omarchy là hướng đúng** cho mục tiêu hiện tại
   (desktop đầy đủ, touch/gesture, remote-work).
2. Nếu làm distro riêng: **dùng boot tool/chain + kernel + firmware của Orchard**,
   chỉ thay userland/rootfs. **Không tự viết boot chain mới.**
3. **Rust không phải giải pháp cho độ mượt**: GPU/compositor/toolkit quyết định;
   Rust chỉ nên dùng cho component cụ thể (launcher, gesture daemon, CLI).
4. **Android/ColorOS không an toàn hơn và không tốt hơn** cho máy này; xem mục 3.

## 1. Vì sao tối ưu Orchard thắng

- Boot chain checkm8 → iBSS/iBEC → m1n1 → Linux đã chạy ổn; viết lại là rủi ro
  lớn, không tăng tốc.
- Orchard đã có kernel, device tree, firmware, installer và **GPU PowerVR A7**
  (experimental) — thứ khó nhất. `gpu-probe` pass, desktop đã render bằng GPU.
- Vấn đề còn lại là userland: qs startup/CPU, touch/gesture, charging. Đây là
  việc tối ưu/fork userland, không phải viết lại boot.
- Một distro mới không tự có GPU driver/touch/Wi-Fi/charging; vẫn phải dùng
  kernel/driver của Orchard hoặc viết lại từ đầu — lợi ích gần như bằng 0.

## 2. Nếu làm distro riêng

- **Nên**: fork `omarchy-a` hoặc `minimal-linux`, dùng `orchard build/install`,
  giữ kernel/DT/firmware/GPU; thay shell/compositor/app set; thêm gesture.
- **Không nên**: tự viết bootloader/boot chain. Checkm8 + m1n1 + iBSS/iBEC là
  phần đã được cộng đồng kiểm chứng; tự viết chỉ tăng nguy cơ brick/không boot.
- Rust: có thể viết lại launcher/panel/gesture daemon bằng Rust nếu muốn, nhưng
  không viết lại toàn bộ distro bằng Rust để mong mượt hơn. Độ mượt đến từ GPU,
  compositor và toolkit, không từ ngôn ngữ userland.

## 3. Android/ColorOS có an toàn và tốt hơn?

### Khả thi
- Không có port Android/ColorOS nào cho iPad Air 1 (A7/S5L8960X) trong cộng
  đồng; tìm thấy chủ yếu là Linux (Orchard, postmarketOS generic apple-idevice).
- ColorOS là Android skin đóng của OPPO, gắn với phần cứng OPPO; không có BSP/
  blob/HAL cho iPad. Muốn port phải làm kernel + HAL (display/GPU/touch/Wi-Fi/
  charger/PMIC/sensor) + Android framework + SELinux/verified boot.
- GPU: Android cần gralloc/HWC + PowerVR driver/HAL. Orchard đã làm được path
  Linux (Mesa/Vulkan/Zink); Android không tự có path đó.

### An toàn
- Không brick BootROM (checkm8), nhưng rủi ro partition/boot/flash tương tự;
  recovery vẫn qua DFU/restore.
- ColorOS đóng, có blob/telemetry, ít audit được; HAL tự viết dễ lỗi bảo mật/
  thermal/charging. Orchard/Omarchy mã nguồn mở, audit được.
- Vì vậy Android/ColorOS **không an toàn hơn**; khả năng cao là kém an toàn hơn
  do thành phần đóng/không kiểm chứng.

### Hiệu năng
- Android có UI cảm ứng trưởng thành, nhưng ColorOS nặng; iPad Air 1 chỉ 932 MB
  RAM, GPU PowerVR không có blob Android. Android Go/LineageOS nhẹ hơn nhưng
  vẫn là dự án port khổng lồ, và GPU/HWC vẫn là vấn đề.
- Desktop Orchard hiện đã dùng GPU; Android nhiều khả năng chậm hơn, không
  mượt hơn, trừ khi có vendor GPU blob/HAL (không có).

**Kết luận**: Android/ColorOS không phải hướng an toàn/tốt hơn cho iPad Air 1.
Nếu muốn trải nghiệm mobile Linux khác, postmarketOS `apple-idevice` là lựa chọn
Linux để thử (không phải Android), nhưng Orchard đang có lợi thế GPU A7.

## 4. Đề xuất cuối

- Giữ Orchard boot chain + kernel + GPU; tối ưu/fork userland Omarchy.
- Trước mắt: sạc ≥40%, test touch/gesture, tối ưu qs, cold boot 3/3, recovery
  2/2.
- Sau đó, nếu muốn sản phẩm riêng: fork `omarchy-a`/`minimal-linux`, dùng
  `orchard build/install`, thêm gesture/Rust component; không viết boot mới.
- Android/ColorOS: chỉ nên là dự án nghiên cứu riêng trên máy khác, không phải
  hướng chính cho máy này.
