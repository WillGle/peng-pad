# Lộ trình “iOS Linux” trên iPad Air 1 (J71)

Cập nhật: 2026-12-04. Mục tiêu: cảm giác mượt/phản hồi như iOS, tài nguyên
(RAM/CPU/pin) được dùng thông minh — không chỉ là “cài Arch” hay “đổi distro”.

## 0. “iOS-like” thực sự là gì?

Không phải package base hay bootloader. Nó là tổ hợp:

1. **Touch-to-photon thấp** (thời gian từ chạm đến pixel) — mục tiêu <50 ms.
2. **Frame pacing ổn định** — 60 fps, jank <1%, không giật khi scroll/animation.
3. **Input ưu tiên** — touch/gesture được xử lý trước background work.
4. **App lifecycle** — app nền bị freeze/giết, RAM giải phóng ngay.
5. **Power management** — CPU/GPU DVFS, runtime suspend, Wi-Fi power save,
   sạc/thermal ổn định.
6. **Shell/compositor nhẹ, GPU-first** — không render liên tục khi idle.

## 1. Hiện trạng đo được (10:06 2026-12-04)

| Hạng mục | Hiện tại | Ghi chú |
|---|---|---|
| GPU | PowerVR A7 experimental, `GPU-PROBE PASS` | `powervr.exp_hw_support=1`; Zink/Vulkan; cold boot GPU **1/3** |
| qs idle 5 s | **~1% CPU** | đo `/proc/<pid>/stat` trong 5 s |
| qs average | ~12% CPU, RSS **193 MB** | average gồm startup/periodic; startup ~1–2 phút |
| labwc | ~50–59 MB, ~3–4% CPU | pixman/gles2 + Zink, forced composition |
| RAM | 702 MB used / 230 MB available | swap ~148 MB (zram) |
| Pin | **19%, Discharging, −1.24 A** | laptop USB 500 mA; blocker |
| Touch/gesture | chưa test đủ | cần đo touch-to-photon |
| Recovery | 0/2 | cold boot 1/3 |

**Kết luận:** GPU foundation đã có; nhưng UX stack (compositor, shell, gesture,
app lifecycle, power) chưa đạt iOS-like. qs idle 1% là điểm tốt, nhưng startup
1–2 phút và touch latency chưa đo là vấn đề lớn.

## 2. Mục tiêu đo được (acceptance)

- Touch-to-photon **<50 ms**; 60 fps; jank **<1%** khi scroll/animation.
- qs/shell idle **<3% CPU**, RSS **<100 MB**; compositor idle **<5%**.
- Cold boot **<20 s**; desktop first frame **<10 s**.
- Suspend/resume **<1 s**; idle drain **<1%/h**; sạc dương với adapter 12 W.
- Không GPU fault/hang; cold boot **3/3**, recovery **2/2**.

## 3. Gap analysis

- **Display/GPU:** simpledrm không scanout dma-buf → wlroots phải composite/
  copy (`WLR_SCENE_DISABLE_DIRECT_SCANOUT=1`); chưa có KMS display driver thật,
  chưa direct scanout/vsync/fences; Mesa PowerVR là experimental/compute-only.
- **Compositor:** labwc + Zink; chưa frame pacing/damage tối ưu; chưa gesture
  native; chưa đo input latency.
- **Shell:** qs 193 MB, startup 1–2 phút, binding loop notifications, warning
  thiếu `magick`/`hyprctl`; animation/effect chưa có config tắt.
- **Input:** chưa có gesture daemon; touch chỉ là pointer cơ bản; OSK wvkbd đã
  chạy nhưng chưa test auto-show/resize/predictive.
- **Memory/power:** 932 MB; chưa app lifecycle/OOM killer; charger chỉ 500 mA.
- **Apps:** thin client (SSH/mosh/tmux) hiệu quả; local browser/app nặng sẽ
  không iOS-like nếu không có GPU/WebRender tối ưu.

## 4. Các workstream cần làm

### A. Kernel / GPU / display
- Ổn định `powervr` + Mesa PowerVR/Zink: test 3/3, không fault, runtime PM,
  DVFS, thermal.
- Display KMS driver thật cho panel iPad: dma-buf scanout, vsync/fences,
  direct scanout, giảm copy 1536×2048.
- Touch IRQ latency, power/wakeup; Wi-Fi power save/latency.

### B. Compositor
- Giữ labwc đã tối ưu hoặc viết compositor mới (wlroots/Smithay) với:
  GPU render, damage tracking, frame pacing, direct scanout, gesture native,
  input priority.
- Tránh render 60 fps khi idle; chỉ render khi damage.

### C. Shell
- **Thay qs** bằng shell nhẹ, touch-first (Qt Quick GPU tối ưu, hoặc Rust:
  Smithay/iced/Slint/LVGL) — budget <100 MB, idle <3% CPU.
- Hoặc tối ưu qs: lazy-load plugin, bỏ animation vô hạn, sửa binding loop,
  cache wallpaper, giảm scene graph; nhưng qs vẫn là Qt Quick nặng.
- Bar/launcher/notification/control-center/OSK phải đủ chức năng, touch target
  lớn, gesture-first.

### D. Input / gesture
- `lisgd` hoặc gesture native trong compositor: swipe cạnh trái back, swipe
  cạnh dưới home, 3-ngón đổi workspace, pinch, long-press.
- Đo touch-to-photon bằng `libinput measure touchscreen` + timestamp/frame.
- OSK: auto-show/hide, resize cửa sổ, predictive text.

### E. Memory / power
- zram (đã có), cgroup v2, `systemd-oomd`/`earlyoom`, app freeze/kill.
- `vm.swappiness`, MGLRU, page cache; giới hạn daemon (portal/at-spi chỉ bật
  khi cần).
- CPU governor, GPU runtime PM, Wi-Fi PS, suspend; sạc 12 W + thermal.

### F. Apps
- Thin client là路径 hiệu quả nhất: SSH/mosh/tmux, remote browser.
- Local app: chọn nhẹ, tránh Electron; Firefox WebRender/GPU nếu ổn định.
- App lifecycle: một foreground, freeze background, giải phóng RAM.

### G. Build / distro
- Giữ **Orchard boot chain + kernel + firmware + GPU**.
- Fork userland `omarchy-a`/`minimal-linux` (Arch-based) hoặc build image tối
  giản; pin snapshot để tránh rolling update phá GPU experimental.
- CI/QEMU/device test, A/B/rollback, log.

### H. Đo lường
- Touch-to-photon, frame timing (ftrace/perf), jank, idle CPU/RAM, boot,
  suspend/resume, charge/thermal. Mỗi thay đổi phải có số đo trước/sau.

## 5. Arch Linux có “better fit” hơn không?

- **Omarchy A hiện tại đã là Arch-based.** Đổi sang Arch hay “viết lại bằng
  Arch” **không tự động mượt hơn**: pacman/AUR không thay đổi compositor,
  frame pacing, touch latency, GPU scanout, app lifecycle.
- Arch là base tốt nếu bạn muốn **kiểm soát package/Mesa/Quickshell**; nhưng
  nên **pin snapshot** vì rolling update dễ phá `powervr` experimental.
- Nếu “Arch” nghĩa là **kiến trúc mới** (Rust compositor/shell): đó là hướng
  đúng cho **component**, không phải viết lại toàn bộ distro/boot.
- Differentiator của iOS-like là **UX stack**, không phải package base.

## 6. Boot: Orchard hay tự viết?

- **Dùng Orchard boot tool/chain + kernel + firmware + GPU.** Checkm8/iBSS/
  iBEC/m1n1 đã chạy; viết mới không tăng tốc, chỉ tăng rủi ro.
- Nếu làm distro: fork userland, giữ boot/kernel; đóng gói image bằng
  `orchard build/install`.
- Rust: dùng cho compositor/shell/gesture daemon nếu muốn; không viết lại
  toàn bộ distro bằng Rust để mong mượt.

## 7. Phase / gate

- **Phase 0:** sạc ≥40%; cold boot 3/3 + recovery 2/2 với GPU.
- **Phase 1:** profile qs startup/touch; tối ưu lazy-load/animation/binding
  loop; đo touch-to-photon; mục tiêu idle <3%, startup <10 s.
- **Phase 2:** gesture + OSK; test thao tác thực tế.
- **Phase 3:** prototype shell/compositor nhẹ (Qt Quick GPU hoặc Rust) — so
  sánh qs; budget <100 MB, idle <3%.
- **Phase 4:** image userland tối giản trên Orchard; test 3/3 + 2/2.
- **Phase 5:** chỉ khi đạt target mới cân nhắc distro sản phẩm.

## 8. Next concrete steps

1. **Sạc tường ≥40%** (blocker hiện tại; pin 19%, −1.24 A).
2. Đo touch-to-photon + cảm giác thao tác trên desktop GPU.
3. Tối ưu qs startup: lazy-load, bỏ animation vô hạn, sửa binding loop,
   cài `imagemagick`; đo lại.
4. Thêm gesture (`lisgd`/compositor) và test.
5. Cold boot 3/3 + recovery 2/2; sau đó quyết định shell/compositor mới.
