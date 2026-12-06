# Playbook: tìm nguyên nhân giật / frame không liên tục

Mục tiêu: không tối ưu mù. Mỗi nghi ngờ phải có số đo trước/sau. Máy: iPad Air 1
(J71), Orchard + labwc + qs, GPU PowerVR A7 experimental, 932 MB RAM.

## 1. Phân loại trước khi đo

| Triệu chứng | Tầng cần soi trước |
|---|---|
| Chỉ giật khi SSH/mosh/tmux, UI local mượt | Network/remote: Wi-Fi, UDP, host, mosh |
| Chỉ giật khi mở/đóng app, animation, vuốt qs | qs/QML, Qt Quick, compositor |
| Giật khi kéo cửa sổ/scroll toàn màn hình | Compositor/GPU/scanout |
| Giật cả terminal đơn giản, cả lúc idle | Display/GPU/CPU/memory |
| Chỉ lúc khởi động, sau đó mượt | qs lazy-load, shader cache, GPU probe, systemd |
| Chạm bị trễ nhưng frame vẫn 60 fps | Input/OSK/gesture, touch-to-photon |
| Giật tăng dần theo thời gian | RAM/swap leak, qs/QML leak, thermal |

## 2. Bộ đo tối thiểu (chạy trên iPad)

```sh
# CPU/RAM/swap/PSI
top -b -n1 | head -20
ps -o pid,etime,pcpu,rss,args -C qs,labwc
free -m; swapon --show
cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io
vmstat 1 10

# qs threads + CPU thật trong 5 s
p=$(pgrep -x qs)
u1=$(awk '{print $14}' /proc/$p/stat); s1=$(awk '{print $15}' /proc/$p/stat)
sleep 5
u2=$(awk '{print $14}' /proc/$p/stat); s2=$(awk '{print $15}' /proc/$p/stat)
hz=$(getconf CLK_TCK); echo "qs $(( (u2+s2-u1-s1)*100/(hz*5) ))%"

# GPU/fault/thermal
dmesg | grep -iE 'powervr|gpu.*fault|fault.*gpu|hang|reset|thermal|throttl' | tail -30
for z in /sys/class/thermal/thermal_zone*; do echo "$z=$(cat $z/temp)"; done
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq
```

## 3. Nghi phạm theo tầng

### A. qs / QML (shell)
- qs ~193 MB, average 12%, startup 1–2 phút; idle 5 s ~1%.
- Dấu hiệu: binding loop notifications, `Animation.Infinite` trong plugin bật,
  timer/clock, warning thiếu `magick`/`hyprctl`.
- Đo:
  ```sh
  QSG_RENDER_TIMING=1 qs -p /usr/share/omarchy/shell/shell.qml
  QSG_RENDER_LOOP=basic qs -p /usr/share/omarchy/shell/shell.qml
  perf top -p $(pgrep -x qs)
  perf record -g -p $(pgrep -x qs) -- sleep 5
  ```
- Tối ưu: lazy-load plugin, tắt animation vô hạn, sửa binding loop, cache
  wallpaper, giảm plugin trên bar, thay qs bằng shell nhẹ.

### B. Compositor / scanout
- labwc + wlroots; `WLR_RENDERER=gles2`, Zink; `WLR_SCENE_DISABLE_DIRECT_SCANOUT=1`
  vì simpledrm không nhận dma-buf.
- Đo:
  ```sh
  wlr-randr                       # mode/refresh/scale
  modetest -v 2>/dev/null | head  # nếu có libdrm tools
  drm_info 2>/dev/null | head     # nếu có
  perf trace -e drm:drm_vblank_event -- sleep 5
  ```
- Tối ưu: direct scanout/KMS driver thật, giảm full-frame copy, thử
  `WLR_DRM_NO_MODIFIERS=1`, `WLR_NO_HARDWARE_CURSORS=1`, 30 Hz nếu 60 Hz không
  giữ nổi; giảm resolution/scale nếu panel cho phép.

### C. GPU PowerVR / Zink
- `powervr` experimental, `Mesa PowerVR G3 (A7, compute only)`, Zink.
- Đo:
  ```sh
  journalctl -t omarchy-gpu-probe -n 5
  dmesg | grep -i powervr
  vulkaninfo --summary | grep -iE 'PowerVR|driver'
  /usr/lib/omarchy-a/gpu-probe /dev/dri/renderD128 /dev/dri/card0
  ```
- Tối ưu: shader cache (`MESA_DISK_CACHE_SINGLE_FILE=1`), giảm effect/shader,
  kiểm tra runtime PM/frequency; nếu GPU fault/hang → fallback software và báo
  Orchard.

### D. RAM / memory pressure
- 932 MB; qs 193 MB + labwc 50 MB + portal/pipewire; swap zram.
- Đo: `free -m`, `cat /proc/pressure/memory`, `vmstat 1`, `dmesg | grep -i oom`.
- Tối ưu: zram (đã có), cgroup v2, `systemd-oomd`/`earlyoom`, freeze app nền,
  giảm daemon, `vm.swappiness` phù hợp zram; tránh qs leak.

### E. CPU / thermal / power
- A7 2 nhân; qs/labwc/pipewire/NetworkManager. Pin 19%, sạc laptop 500 mA.
- Đo: `top -H`, `cpufreq`, thermal zones, `dmesg` charger/thermal.
- Tối ưu: sạc tường 12 W, schedutil, tắt daemon không dùng, tránh thermal
  throttle; không test nặng dưới 40%.

### F. Input / touch / gesture
- Touch chỉ là pointer cơ bản; chưa có gesture daemon; OSK wvkbd.
- Đo:
  ```sh
  libinput debug-events --show-keycodes
  libinput measure touchscreen /dev/input/eventX
  ```
- Touch-to-photon: dùng camera 240 fps hoặc timestamp input vs frame callback;
  mục tiêu <50 ms.
- Tối ưu: `lisgd`/gesture native, touch target lớn, OSK auto-show/resize,
  giảm animation khi chạm.

### G. Network (chỉ khi remote)
- Nếu chỉ SSH/mosh lag: `ping -c 50 -i 0.2 1.1.1.1`, `mtr`, `iperf3 -u`,
  `iw dev wlan0 get power_save`, `tc qdisc show`.
- Tối ưu: Wi-Fi power save, 5 GHz/AP, mosh UDP, host load, có dây nếu có thể.

## 4. Thứ tự thực hiện

1. **Phân loại** local UI vs remote; idle vs interaction; startup vs steady.
2. **Đo 5 s CPU qs + PSI + free + dmesg GPU** — rẻ, xác định CPU/RAM/GPU fault.
3. Nếu CPU qs cao khi thao tác: `perf record` qs trong lúc vuốt; xem QML
   binding/animation.
4. Nếu frame không đều dù CPU thấp: đo vblank/frame timing + scanout; nghi
   compositor/GPU/simpledrm.
5. Nếu chạm trễ: đo input/touch-to-photon; nghi `libinput`/gesture/OSK.
6. Nếu chỉ remote: đo network/mosh.
7. Mỗi lần chỉ đổi **một biến**, ghi trước/sau vào `docs/OPTIMIZATION.md`.

## 5. Nguyên tắc

- Không tối ưu theo cảm giác; phải có số.
- Ưu tiên tầng gần panel: scanout/vblank → compositor → shell → app.
- GPU experimental: nếu fault/hang, fallback software trước, đừng cố ép.
- Pin <40%: không test nặng/DFU; kết quả sẽ sai vì throttling/nguồn.

## 6. Đo frame timing có kiểm soát (QSG_RENDER_TIMING)

Qt Quick ghi mỗi frame khi bật `QSG_RENDER_TIMING=1`:

```text
[window 0x...][render thread] syncAndRender: start, elapsed since last call: 16 ms
[window 0x...][render thread] syncAndRender: frame rendered in 8ms, sync=1, render=7, swap=0
[window 0x...][render thread] time in renderer: total=9ms, ...
```

- `elapsed since last call` = khoảng cách giữa hai vòng render; 60 Hz ≈ 16.7 ms.
- `frame rendered in` = thời gian Qt dựng một frame; >16 ms là có nguy cơ rớt frame.
- Đây là **frame pacing**, không phải touch-to-photon. Muốn đo photon thật cần
  camera 240 fps hoặc timestamp input→frame callback; nếu không có, ghi rõ là
  "frame timing + input event timing", không gọi là latency tuyệt đối.

### Quy trình an toàn

1. Chỉ làm khi **desktop đang mở, không khoá**. Kill qs lúc đang khoá có thể để
   lại ext-session-lock mồ côi (F22).
2. Khởi động lại qs với timing (giữ nguyên GPU env):
   ```sh
   QSG_RENDER_TIMING=1 QT_MESSAGE_PATTERN='%{time process} %{message}' \
     qs -p /usr/share/omarchy/shell/shell.qml \
     >/run/user/1000/omarchy-shell-timing.log 2>&1
   ```
3. Cho qs ổn định 30–60 s, rồi thao tác: tap, swipe cạnh trái, scroll, mở/đóng
   panel. Chạy touch probe song song để biết có event:
   ```sh
   python3 scripts/touch-probe.py 120 500
   ```
4. Kéo log + parse từ host (read-only, không restart gì):
   ```sh
   scripts/ipad-pull-timing.sh            # tự tìm Wi-Fi/USB
   scripts/parse-qs-timing.py LOG --json
   ```
5. Ghi p50/p90/p99/max của `render interval` và `frame total` vào
   `docs/OPTIMIZATION.md`, kèm thời điểm, pin, nhiệt, tác vụ đang làm.

### Ngưỡng đọc nhanh

| Số đo | Đạt (iOS-like) | Cần cải thiện |
|---|---|---|
| render interval p50 | 16–17 ms | >20 ms |
| render interval p90 | ≤20 ms | >33 ms (rớt 2 frame) |
| frame total p90 | ≤8 ms | >16 ms |
| frame total max | ≤16 ms | >33 ms |
| input event loss | 0 | có gap >100 ms khi vuốt |

Nếu `render interval` đều nhưng cảm giác vẫn trễ: nghi input/OSK/gesture, không
phải GPU. Nếu `frame total` cao: nghi qs/QML hoặc Zink. Nếu cả hai thấp mà vẫn
giật: nghi compositor/scanout hoặc thermal.
