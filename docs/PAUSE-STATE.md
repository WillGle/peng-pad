# Pause state — 2026-12-04 16:10

> **Đã resume 17:24 (2026-12-04).** Máy đang **awake, unlocked**; VT1 vẫn là
> labwc/qs, inhibitor `ipad-work` block `sleep:idle`, pin ~63%. Tài liệu này giữ
> quy trình pause/resume; trạng thái hiện tại xem `goal.md`.
>

Trạng thái dừng an toàn sau đợt đo Level 1. Không có test/DFU nào đang chạy.

## 1. Trạng thái máy

- iPad **sleep + lock** từ 16:10; USB `05ac:1014` disconnect, Wi-Fi down.
- Lần xác nhận cuối (16:09, USB):
  - `labwc` PID 54280 (gles2), `qs` PID 54314;
  - `qs lock`: `locked=true`, `sessionLocked=true`, `secure=true`;
  - lock screen **PIN keypad** (ảnh `docs/screenshots/lock-pin-keypad-20261204-1607.png`);
  - VT `tty1`; power **73%**, `Discharging −0.227 A`, temp 38.8°C.
- Session mới `c5` (sau F17) đang dùng; session cũ `c1` vẫn còn trong
  `loginctl` nhưng không có labwc/qs. **Không terminate c1** khi pause.
- Không còn tiến trình test: VT2 labwc/foot/fastclock đã bị kill; không còn
  `strace`/`touch-probe`/`fastclock` trong lần check cuối.
- `/usr/bin/labwc` đã restore bản thật; `/etc/omarchy-labwc-test.conf` đã xoá.
- Test wrapper/conf tạm nằm ở `/tmp` (mất khi reboot), không ảnh hưởng session.

## 2. Resume

1. Nhấn **Home/Power** để đánh thức.
2. Nếu lock screen hiện keypad: nhập PIN **474601** (6 số, tự submit).
   - Không dùng password 44 ký tự.
   - Sai 5 lần → `pam_faillock` khoá 5 phút.
3. Cắm **USB data** (172.16.42.1) hoặc Wi-Fi (192.168.1.104).
4. Kiểm tra:
   ```sh
   cd /mnt/vault/dev/hardware-lab/ipad-jb
   scripts/ipad-session.sh status
   ```
5. Nếu màn đen/lock kẹt: `scripts/ipad-session.sh restart-labwc` (không đụng
   greetd). Nếu session đã rơi vào `omarchy-session-failed`: dùng F17 trong
   `docs/FAILURES.md`.
6. Sạc: cắm **adapter tường 12 W/2.4 A**; trước test nặng/DFU cần
   `status=Charging` và current dương.

## 3. Kết quả chốt (đã ghi docs)

- Display/DRM: framebuffer **2.06 GB/s**, page flip **164–175 Hz**, output
  latency **53 ms**. Không phải nút thắt.
- **Labwc pixman và gles2 đều ~60 fps** với client 60 Hz trên VT2. Test terminal
  16.5 Hz trước đó bị client `sleep 0.05` giới hạn.
- **qs/Quickshell là nút thắt**: panel ~5 fps, software render p90 29.7 ms,
  swap p90 44–101 ms.
- **Level 1**: giữ Orchard boot/kernel/DTB/firmware/GPU + labwc; **bỏ qs**;
  shell nhẹ (foot/tmux + layer-shell). Không cần compositor/display driver mới.
- Chi tiết: `docs/COMPOSITOR-PATH.md`, `docs/OPTIMIZATION.md` §7,
  `docs/TEST-PLAN.md` §13–15, `docs/NEW-DISTRO-COMPONENTS.md`.

## 4. Việc tiếp theo (khi resume)

1. Prototype minimal session trên **VT2** (an toàn): labwc + foot/tmux +
   layer-shell bar/launcher; không qs.
2. Thêm touch/gesture/OSK/lock/brightness/rotation/power; đo frame/RAM/latency.
3. Nếu đạt target (60 Hz, RAM ≤ 500 MB, input→visual ≤ 100 ms): build rootfs
   `ipad-work` (Alpine/OpenRC hoặc Arch minimal), giữ `/boot` + rollback.
4. Sau cùng: cold boot 3/3 + recovery 2/2; chỉ khi pin/sạc ổn định.

## 5. Không làm khi pause

- Không tắt nguồn/DFU nếu không có host: cold boot là **tethered**.
- Không kill/restart `qs` khi đang lock (F22).
- Không live-swap compositor VT1 (F23/F24); dùng VT2/nested.
- Không flash/xoá userland khi chưa có backup + rollback + gate.
- Không để máy xả pin lâu trên USB laptop; dùng sạc tường 12 W.
