# GPU PowerVR A7 trên iPad Air 1 (J71)

Cập nhật: 2026-12-04. Trạng thái: **experimental, đã chạy được desktop
Omarchy bằng GPU** trên J71 (cùng SoC S5L8960X với J72 đã được Orchard test).

## Bằng chứng

- Kernel: `CONFIG_DRM_POWERVR=m`, `CONFIG_DRM_POWERVR_APPLE=y`; module
  `powervr` có alias `of:N*T*Capple,s5l8960x-gpu`.
- Bật `exp_hw_support=1` (module parameter) → kernel log:
  ```text
  powervr 201000000.gpu: A7 GPU: CORE_REVISION 0x00014600 CORE_ID 0x011b0403
  powervr 201000000.gpu: [drm] Running on unsupported hardware; you may encounter bugs!
  [drm] Initialized powervr 1.0.0 for 201000000.gpu on minor 1
  ```
- `/dev/dri/card1` và `/dev/dri/renderD128` xuất hiện; `/dev/dri/card0` vẫn là
  simpledrm (display).
- `vulkaninfo --summary`:
  ```text
  deviceName = PowerVR Apple A7
  driverName = Mesa PowerVR G3 (A7, compute only)
  ```
- `gpu-probe` (đúng path Orchard dùng trong login script):
  ```text
  GPU-PROBE PASS renderer=zink Vulkan 1.2(PowerVR Apple A7
  (IMAGINATION_OPEN_SOURCE_MESA)) egl=device size=1536x2048
  render=/dev/dri/renderD128 display=/dev/dri/card0
  ```
- Login script (`/usr/libexec/arch-ipad-login-session`) tự chọn GPU:
  ```text
  GPU desktop after 0.3 s: GPU-PROBE PASS ...
  ```
  Cache: `~/.cache/omarchy-a/gpu-probe.cache`.
- Env của labwc/qs khi chạy GPU:
  ```text
  WLR_RENDERER=gles2
  WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128
  WLR_DRM_DEVICES=/dev/dri/card0
  WLR_SCENE_DISABLE_DIRECT_SCANOUT=1
  MESA_LOADER_DRIVER_OVERRIDE=zink
  PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1
  GSK_RENDERER=vulkan
  QSG_NO_DEPTH_BUFFER=1
  QSG_NO_STENCIL_BUFFER=1
  ```
- Ảnh desktop GPU: [`screenshots/gpu-desktop.png`](screenshots/gpu-desktop.png).
  Ảnh lúc mới start (còn logo): [`screenshots/gpu-startup-logo.png`](screenshots/gpu-startup-logo.png).

## Cách bật (đã áp dụng)

Tạo `/etc/modprobe.d/powervr-exp.conf`:

```text
options powervr exp_hw_support=1
```

Sau boot, module tự load với cờ này; login script tự chạy `gpu-probe` và chọn
GPU nếu pass. Không cần set env thủ công cho labwc/qs.

Nếu module đã load với cờ tắt trong lúc đang chạy, có thể bật runtime:

```sh
sudo sh -c 'echo 1 > /sys/module/powervr/parameters/exp_hw_support'
sudo sh -c 'echo 201000000.gpu > /sys/bus/platform/drivers/powervr/bind'
```

## Fallback về software

```sh
sudo rm -f /etc/modprobe.d/powervr-exp.conf
sudo sh -c 'echo 201000000.gpu > /sys/bus/platform/drivers/powervr/unbind'
# restart session hoặc reboot
```

Nếu `renderD128` không còn, login script tự quay lại `WLR_RENDERER=pixman`,
`QT_QUICK_BACKEND=software`; desktop vẫn chạy (chậm hơn).

## Hạn chế / rủi ro

- Đây là path **experimental**: kernel log ghi “unsupported hardware”, Mesa ghi
  “not a conformant Vulkan implementation”. Có thể gặp bug/hang; luôn giữ khả
  năng DFU + force-off.
- Lần đầu vào desktop GPU mất ~2 phút: qs/Zink compile shader, qs ăn 69% CPU
  lúc 21 s; sau ~3 phút còn ~12.9% CPU. Ảnh `gpu-startup-logo.png` chụp đúng
  giai đoạn này.
- RAM: lúc desktop GPU đã ổn định ~769 MB used / 163 MB available; qs ~230 MB,
  labwc ~50 MB.
- Pin lúc test: **16%, Discharging, -1.37 A**, `input_current_limit=500000`
  (laptop USB SDP). **Không test tiếp dưới 40%**; dùng sạc tường 12 W.
- qs vẫn còn warning (thiếu `magick`, `hyprctl`, binding loop) — không phải lỗi
  GPU nhưng ảnh hưởng startup/CPU.
- Chưa test đủ touch/gesture và cold boot 3/3 với GPU.
