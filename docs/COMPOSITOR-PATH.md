# Display/compositor path — kết luận đúng sau test VT2

Cập nhật: 2026-12-04 16:06. Nguồn: `docs/OPTIMIZATION.md` §7.6–7.8,
`docs/TEST-PLAN.md` §14–15, F22–F24.

## 1. Số đo quyết định

| Lớp | Số đo | Kết luận |
|---|---|---|
| Framebuffer `/dev/fb0` | 12.58 MB / **6.11 ms** ≈ **2.06 GB/s** | Memory/panel copy đủ nhanh |
| DRM page flip (`modetest -v`, VT2) | **164–175 Hz** (steady ~170 Hz) | Kernel/DRM submit >> 60 Hz |
| Output latency (foot epoch + grim) | frame cuối **53 ms** trước grim start | Output path không e-ink |
| VT2 labwc **pixman** + client 60 Hz | timestamp **16–17 ms**, ~**60 fps** | Compositor pixman đủ 60 Hz |
| VT2 labwc **gles2** + client 60 Hz | timestamp **16–17 ms**, ~**60 fps** | Compositor gles2 đủ 60 Hz |
| qs panel animation | **~5 fps**, swap p90 44–101 ms | qs/Qt Quick là nút thắt |
| strace labwc | hàng nghìn `SYNCOBJ_*`, `PRIME_*`, `DMA_BUF_*`, `PVR_*` | Overhead Zink/GBM, nhưng không chặn 60 Hz cho client đơn giản |

**Kết luận**: display/DRM/labwc **không phải** nút thắt. Test terminal 16.5 Hz
trước đó bị **client** giới hạn (`date; sleep 0.05` ≈ 15 Hz). Với client 60 Hz,
cả pixman và gles2 đều đạt ~60 fps. **qs/Quickshell mới là nút thắt** (panel
~5 fps, QML render 29.7 ms p90 khi software, swap 78–101 ms khi GPU).

## 2. Level 1 action (chốt lại)

Giữ Orchard boot/kernel/DTB/firmware/GPU + **giữ labwc**. Chỉ thay userland:

1. **Bỏ qs/Quickshell**.
2. **Shell nhẹ**: foot/tmux trước; layer-shell bar/launcher sau; render đơn giản,
   không animation/QML nặng.
3. **Compositor**: giữ labwc gles2 (ít CPU, nhiều RAM) hoặc pixman (nhiều CPU,
   ít RAM). Cả hai đạt 60 Hz với client đơn giản; chọn theo pin/RAM.
4. **Touch/gesture/OSK/lock/brightness/rotation/power**: port
   `arch-ipad-*`/`omarchy-powerd`/`omarchy-keyboard` hoặc viết lại.
5. Không cần viết display driver/compositor mới để đạt 60 Hz.

## 3. Test VT2 an toàn (đã dùng)

- VT1 vẫn là session thật (labwc/qs). `openvt -c 2 -s -w -- <script>` chuyển
  sang VT2, chạy compositor/test, rồi script tự `VT_ACTIVATE 1`.
- VT2 chạy labwc pixman/gles2 với `XDG_CONFIG_HOME=/tmp/labwc-test-config`
  (autostart chỉ foot/fastclock), `WLR_BACKEND=drm`, `XDG_VTNR=2`.
- Kết quả: cả pixman và gles2 ~60 fps; VT1 session nguyên sau test.
- Đây là cách test compositor/shell an toàn, không live-swap compositor VT1
  (F24).

## 4. Ngưỡng cần đạt trước khi build rootfs

- Terminal/foot 60 Hz: timestamp 16–17 ms, không gap > 33 ms.
- Shell nhẹ: frame interval p50 ≤ 20 ms, p90 ≤ 33 ms.
- Touch input → visual: ≤ 100 ms.
- RAM idle: ≤ 500 MB; shell CPU idle ≤ 5%.
- Giữ touch, rotation, brightness, audio, Wi-Fi/BT, charger, OSK, PIN lock.

## 5. Việc không làm

- Không thay compositor/display path chỉ vì test terminal 15 Hz — đó là client.
- Không live-swap compositor VT1 (F23/F24); dùng VT2/nested.
- Không flash/DFU khi chưa có shell nhẹ đạt target và pin ổn định.
- Không bỏ Orchard kernel/DTB/firmware/GPU; chỉ thay userland/shell.
