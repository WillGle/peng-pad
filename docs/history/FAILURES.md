# Failure log & safety assessment — iPad Air 1 (j71)

Cập nhật: 2026-12-04. Tài liệu này ghi **toàn bộ failure đã gặp**, root cause,
cách xử lý, và đánh giá an toàn trước khi quyết định viết distro mới.

> **Đính chính 2026-12-05:** các mục pin 16–28% / `Discharging` bên dưới là
> quan sát lịch sử ngày 2026-12-04, không phải nguyên nhân của các lần DFU
> thất bại ngày 2026-12-05. Lần boot Orchard thành công chỉ ở **20%**, hiện
> iPad **60%**. Pin đã bị loại khỏi giả thuyết boot fail; blocker hiện tại là
> host USB/xHCI re-enumeration sau PATCH.

## 0. Kết luận an toàn ngắn

- **Không có bằng chứng brick BootROM.** checkm8/iBSS/iBEC/m1n1 không ghi vào
  BootROM; mọi failure đều qua được bằng DFU/cài lại/restore iPadOS.
- Failure hiện tại là **software/orchestration**: host udev rule, RAM SSH host key,
  boot-entry path, USB gadget/charger role — không phải CPU/RAM/storage hỏng.
- **Rủi ro lúc đó (2026-12-04) là pin yếu + sạc không vào.** Pin 28%, `Discharging`
  ~−97 mA; ghi NAND ở mức pin này có thể mất điện giữa chừng → corrupt
  rootfs/boot. Đây là rủi ro ghi NAND, không phải nguyên nhân DFU fail ngày
  2026-12-05 (xem đính chính đầu trang).
- **Chưa nên viết distro mới.** Cần ổn định boot/recovery trước; nếu làm thì
  **fork userland**, giữ nguyên Orchard boot chain, test QEMU/disk/RAM trước khi flash.

## 1. Failure timeline

| # | Thời điểm | Triệu chứng | Root cause | Xử lý | Trạng thái |
|---|---|---|---|---|---|
| F1 | 08:33 | `orchard launch` đòi cài USB rule, `pkexec`/`sudo` fail | `/etc/udev/rules.d` read-only trên NixOS; CLI only checks `/etc` | Patch binary `/etc`→`/run`; `doctor` ready | ✅ workaround |
| F2 | 08:25 | “RAM payload SSH did not come up”; host key changed | RAM payload sinh SSH key mới mỗi boot; `network_known_hosts` cũ | `ssh-keygen -R 172.16.42.1 -f .../ram-ssh/network_known_hosts` | ✅ fixed |
| F3 | 08:26 | Warm restart “missing kernel or initramfs” | Script giả định `/boot/Image`, thực tế entry nested `/omarchy-a-.../linux` | Parse `linux`/`initrd` từ boot entry | ✅ script fixed |
| F4 | 08:27 | Warm restart load kernel nhưng USB không trở lại | Chưa rõ: kexec/initrd/DT hoặc USB gadget | Cold boot là fallback | ❌ unresolved |
| F5 | 08:31 | Recovery chạy ở pin 28%, sạc net âm | Không có guard battery/charger | Cần guard >=40% + net charge | ⚠️ risk |
| F6 | 07:09 | `sudo` sai mật khẩu | `secrets/password.txt` không khớp hash đã cài | RAM payload `chpasswd` (`password/polkit step exited 0`) | ✅ written, chưa verify |
| F7 | 07:00+ | qs 200 MB/17% CPU, leak 1.3 GB swap; Qt 6.12.0 vs 6.12.1 | Quickshell package lệch ABI, shell nặng | Tắt qs; dự kiến thay bằng session/launcher nhẹ | ⚠️ mitigation |
| F8 | 07:14–07:33 | Touch reset 7 lần, error −75/−71/−90 | Memory pressure khi qs+Firefox | qs off → touch idle/load không reset | ✅ mitigated |
| F9 | 08:10 | Wi-Fi connect `Not authorized to control networking` | Polkit NetworkManager không cho user `tablet` | Rule `61-tablet-network.rules` đã thêm vào rootfs | ⚠️ chưa verify |
| F10 | 08:20 | Pin 28%, `Discharging` −97 mA dù cắm sạc | Laptop USB fallback ~500 mA; `battery outside charging window` | Cần sạc tường/hub có nguồn | ❌ blocker |
| F11 | 08:41 | `orchard launch` báo “Starting Omarchy A” nhưng USB absent | m1n1 start command sent; installed kernel/gadget không lên, hoặc charger giữ data off | Chưa xác định; cần xem màn hình | ❌ current |
| F12 | lịch sử | Pongo did not appear | Cáp USB-C→Lightning Apple / `apple_mfi_fastcharge` | Cáp USB-A; blacklist MFi | ✅ historical |
| F13 | lịch sử | gaster exit 127 | Thiếu libusb trong `LD_LIBRARY_PATH` | Set `...libusb-1.0.29/lib` | ✅ historical |
| F14 | lịch sử | Installer kẹt account screen | PTY/password stdin | `script` + password feed | ✅ historical |
| F15 | 07:36 | Folio fail “no Qt platform plugin” | Launch từ SSH thiếu env Wayland | Set `XDG_RUNTIME_DIR`/`WAYLAND_DISPLAY` | ✅ not hardware |
| F16 | 08:59 | Warm restart sau `e2fsck -fy` vẫn không mang USB trở lại; host chỉ thấy disconnect, không có `4145` | kexec path (F4); journal sạch không cứu được warm restart | Cold boot qua DFU là test duy nhất; không dùng warm restart làm recovery | ❌ unresolved |
| F17 | 09:37–09:43 | Kill session/`loginctl terminate-session` + restart greetd → chỉ còn greeter, `user@1000` failed, mất `/run/user/1000` | Greeter giữ tty1; state `/run/greetd.run`/socket cũ; kill user manager bằng SIGKILL | Stop greetd, `loginctl terminate-user greeter/tablet`, xoá `/run/greetd.run`/socket, start greetd; initial tablet session trở lại | ✅ resolved, lesson |
| F18 | 09:45 | Pin 16%, `Discharging` −1.37 A; `input_current_limit=500000` | Laptop USB SDP chỉ cấp 500 mA; desktop GPU ăn ~1.37 A | Dùng sạc tường 12 W; không DFU/write dưới 40% | ❌ blocker |
| F19 | 09:14+ | `mosh` client “Did not find mosh server startup message”; `mosh-server` chạy tay in `MOSH CONNECT` | Client dùng `-tt`/ProxyCommand; test shell không có PTY kích thước; locale | SSH + tmux hoạt động; mosh là optional; đã sinh locale | ⚠️ partial |
| F20 | 09:43–09:45 | Desktop GPU mất ~2 phút mới hiện; lúc đầu chỉ thấy logo; qs 69% CPU/21 s | qs/Zink compile shader + qs startup; không phải GPU fault | Chờ ổn định; cache Mesa; tối ưu qs | ⚠️ mitigated |
| F21 | 10:22 | Đã cắm sạc: `online=1`, limit 1.5 A nhưng vẫn `Discharging`, current −0.08…−0.27 A | Charger 5 W/laptop hoặc charger IC fallback; pin 20%, 1155 cycle | Dùng adapter 12 W/2.4 A + cáp tốt; tắt màn hình/qs khi sạc | ⚠️ blocker |
| F22 | 14:41–15:04 | Kill qs (timing) khi màn hình đang khoá → màn đen, `LockedHint=no`, grim 9.1 KB, backlight on; sau đó iPad mất Wi-Fi/USB | (1) qs restart thiếu `OMARCHY_TOUCH_MODE=1` → lock hiện ô password thay vì keypad, OSK nằm dưới lock; (2) ext-session-lock mồ côi sau khi kill qs | PIN **474601** (không phải password); restart **labwc** (không đụng greetd) → qs mới có `touch=1`, `locked=false`; desktop trở lại | ✅ resolved 15:04 |
| F23 | 15:28–15:31 | Thử đổi labwc sang pixman: `SIGTERM` rồi `SIGKILL` labwc cũ không thoát trong 20 s; parent wrapper bị `SIGSTOP`; phiên tạm mất compositor | labwc có thể kẹt/chậm thoát khi đang xử lý DRM/GPU; SIGKILL không hiệu lực nếu D-state; dừng wrapper làm không có ai restart | Chỉ dùng `labwc --exit` hoặc test qua VT/khởi động lại session; luôn lưu parent + restore; không SIGKILL mù | ⚠️ workaround, chưa test pixman |
| F24 | 15:50 | Live swap labwc→pixman bằng wrapper `/usr/bin/labwc` + SIGTERM: labwc pixman không start, wrapper loop exit sau 3 lần nhanh → `omarchy-session-failed`, mất desktop | Chưa rõ: pixman renderer hoặc temp config fail; log không ghi lỗi; thay compositor duy nhất là rủi ro cao | F17: stop greetd, terminate greeter, rm run/sock, start greetd → session c5, labwc 54280, qs 54314; restore `/usr/bin/labwc` từ `.real` | ✅ recovered; pixman OK trên VT2 ~60 fps; live-swap bị loại |

## 2. Chi tiết các failure chính

### F1 — Host udev rule `/etc` read-only

- Log: `logs/launch-ibss.log`:
  ```text
  usb access: pkexec: install: cannot create regular file
    '/etc/udev/rules.d/70-orchard-installer.rules': Read-only file system
  usb access: sudo: a terminal is required to read the password
  ```
- `/run/udev/rules.d/70-orchard-installer.rules` đã có và khớp; udev đã load.
- CLI 0.3.16 chỉ đọc `/etc`, nên tưởng chưa cài.
- Fix: copy `orchard` → `orchard-patched`, thay chuỗi `/etc/udev/...` thành
  `/run/udev/...` (cùng độ dài). `orchard-patched doctor` báo `USB access ready`.
- Bài học: build/launch trên NixOS cần workaround này; custom image không bị ảnh
  hưởng vì rule nằm trong rootfs, nhưng host tooling vẫn cần.

### F2 — RAM payload host key

- Log: `RAM payload SSH did not come up` + `REMOTE HOST IDENTIFICATION HAS CHANGED`.
- RAM payload tạo SSH host key mới mỗi lần boot; `network_known_hosts` giữ key cũ.
- Fix: xoá entry `172.16.42.1`; `orchard exec --ram` hoạt động lại.
- Bài học: script recovery phải tự xoá key RAM trước khi SSH, hoặc dùng
  `UserKnownHostsFile=/dev/null` cho RAM.

### F3/F4 — Warm restart

- Script cũ tìm `/boot/Image`/`initramfs*`; boot entry thực tế:
  ```text
  linux /omarchy-a-9f4a3c7c/7.3.0-rc1-orchard-apple-4k/linux
  initrd /omarchy-a-9f4a3c7c/7.3.0-rc1-orchard-apple-4k/initrd
  ```
- Parse đúng entry thì `orchard-warm-restart` báo:
  ```text
  unloaded powervr
  loaded /tmp/Image, command line: root=PARTUUID=... rw rootwait ...
  ```
- Sau đó USB biến mất và không trở lại sau 150s. Có thể:
  - kexec/initrd/DT không đưa USB gadget lên;
  - hoặc charger/role giữ USB data off;
  - hoặc installed kernel boot fail.
- Chưa kết luận. Cold boot qua m1n1 là đường fallback.

### F5 — Battery/charger

- 08:20: `cap=28 status=Discharging cur=-97000 volt=3789000 temp=35.6`.
- `−1.8 A` chỉ là xung; nền ~−97 mA.
- `dmesg`: `battery outside the charging window; holding the fallback`.
- Laptop USB fallback ~500 mA không đủ cho màn hình/radio; cần sạc tường hoặc
  hub/dock có nguồn.
- Rủi ro: DFU/write ở 28% có thể mất điện; nên >=40–50% trước khi flash/DFU dài.

### F7/F8 — Quickshell và touch

- qs 200 MB RSS, 17% CPU, leak swap tới 1.3 GB; Qt ABI 6.12.0 vs 6.12.1.
- Tắt qs: RAM 399 MB, swap 336 MB, idle CPU ~96%; touch reset 7→7.
- Touch dưới CPU load: 50 event, reset 7→7.
- Kết luận: touch ổn khi không còn memory pressure; qs là thủ phạm chính.

### F9 — Wi-Fi polkit

- `nmcli device wifi connect "Will" password ...` →
  `Error: Failed to add/activate new connection: Not authorized to control networking.`
- Scan OK; driver OK. Cần polkit rule cho `NetworkManager.network-control`.
- Rule đã thêm vào rootfs (`61-tablet-network.rules`) nhưng chưa verify sau boot.

### F11 — Current cold boot

- `orchard-patched launch --ibss`:
  ```text
  ✓ iPad Air (Wi-Fi) in DFU mode
  ✓ Starting Omarchy A  it continues on your iPad
  ```
- Sau 150s: USB absent, SSH timeout.
- Không có bằng chứng kernel panic; cần xem màn hình iPad:
  - Omarchy desktop → USB gadget/charger role, không phải boot fail;
  - boot log/đen → installed kernel/initrd fail, cần cold boot/charge.

## 3. Đánh giá an toàn khi viết distro mới

### 3.1 Cái gì không thể brick

- BootROM/DFU: checkm8 ở ROM; Orchard không ghi BootROM.
- iBSS/iBEC/m1n1/kernel: chỉ nằm trong RAM hoặc `/boot`; mất thì cài lại.
- Nếu GPT/rootfs hỏng: vẫn vào DFU, chạy lại `orchard install` hoặc restore iPadOS.

### 3.2 Cái gì có thể mất

- Dữ liệu `/home`, config, secrets.
- Rootfs/boot entries.
- Thời gian và số lần ghi NAND (mỗi lần full install ~765 MB).

### 3.3 Rủi ro thật của custom distro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Installer/partition bug ghi sai | Trung bình | Dùng Orchard installer; test `--disk`/QEMU; không `dd` thủ công |
| Kernel/DT/firmware sửa sai | Cao nếu sửa | Giữ nguyên Orchard kernel/DT/firmware; chỉ đổi userland |
| Boot fail sau flash | Trung bình | Test RAM payload/QEMU; giữ Omarchy index + IPSW |
| Pin yếu mất điện khi ghi | Cao hiện tại | Charge >=40–50%; guard battery; dừng dưới 25% |
| Recovery script lỗi | Cao (đã gặp) | Fix F2/F3/F1; test recovery 3 lần trước khi flash |
| USB/charger role | Trung bình | Dùng hub có nguồn hoặc charge riêng rồi cắm data |

### 3.4 Kết luận

- **Viết distro mới không làm hỏng BootROM**, nhưng tại thời điểm 2026-12-04
  **chưa đủ điều kiện** vì recovery loop còn lỗi, pin khi đó yếu, và installed
  system chưa xác nhận boot. (Sau đó xác nhận pin không phải nguyên nhân boot
  fail: Orchard boot thành công ở 20%.)
- Nếu làm, phải là **fork userland** (Omarchy A hoặc minimal-linux), không viết lại
  boot chain; test QEMU/disk/RAM trước; giữ rollback.
- Trước đó phải qua các cổng:
  1. Cold boot installed system 3/3 lần, USB/SSH lên.
  2. Recovery RAM payload 2/2 lần, không lỗi host key/boot entry.
  3. Pin >=40%, sạc net dương khi idle/terminal.
  4. Wi-Fi + `ssh/tmux/mosh` hoạt động.
  5. Backup/restore path đã kiểm chứng.
- Chỉ sau đó mới đầu tư image/Rust.

## 4. Trạng thái hiện tại & việc cần làm

- Full desktop Omarchy đang chạy; **GPU PowerVR A7 experimental đã bật**:
  `vulkaninfo` thấy `PowerVR Apple A7`, `gpu-probe` PASS, login script chọn
  `GPU desktop after 0.3 s`. Ảnh: `docs/screenshots/gpu-desktop.png`.
- Session env: `WLR_RENDERER=gles2`, `WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128`,
  `MESA_LOADER_DRIVER_OVERRIDE=zink`, `PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1`.
- qs ~230 MB, ~12.9% CPU sau ~3 phút; labwc ~50 MB; RAM ~769 MB used,
  ~163 MB available. Startup GPU ~2 phút (F20).
- **Pin 16%, Discharging, −1.37 A**, `input_current_limit=500000` (laptop USB
  SDP). Đây là blocker: dùng sạc tường 12 W, không test nặng/DFU dưới 40%.
- SSH qua Wi-Fi (`192.168.1.104`) + tmux hoạt động; mosh server chạy nhưng client
  chưa pass (F19) — dùng SSH+tmux trước.
- Việc cần làm ngay:
  1. **Sạc tường ≥40%**; theo dõi `capacity/status/current_now`.
  2. Test touch + gesture trên desktop GPU; đo lại CPU/độ trễ sau khi qs ổn định.
  3. Tối ưu qs (animation/binding loop/thiếu `magick`) hoặc cân nhắc shell nhẹ hơn.
  4. Cold boot 3/3 + recovery 2/2 với GPU; sau đó mới quyết định fork userland.
  5. Không kill session/greetd kiểu thô nữa; nếu cần restart, dùng F17 procedure.

### F22 — Màn khoá kẹt sau khi restart qs (14:41–14:48)

- **Bối cảnh**: 14:41:32 chạy qs với `QSG_RENDER_TIMING=1`. User báo bị khoá,
  màn hình đòi password nhưng bấm Enter không thấy gì.
- **Đã làm**: kill qs timing (PID 11256), chạy lại qs thường (PID 12952),
  `loginctl unlock-session c1`. Kết quả: `Active=yes`, `State=active`,
  `LockedHint=no`, nhưng grim chỉ ra **ảnh đen 9 263 bytes**; backlight
  `2047/2047`, `bl_power=0` (đèn nền vẫn bật); output 1536×2048@60, scale 2.
- **Bằng chứng**:
  - `logs/` không có sự kiện `omarchy lock` nào sau khi qs thường khởi động;
    log chỉ có idle + warning `hyprctl`.
  - `/run/omarchy-handover` rỗng; startup cover của labwc đã timeout sau 6 s,
    nên màn đen không phải splash.
  - 14:47–14:48: Wi-Fi `No route to host`, USB `05ac:1014` disconnect; iPad
    có thể đã sleep vì đang khoá (touch không đánh thức panel; Home/Power mới
    đánh thức).
- **Nguyên nhân đã xác nhận từ code**: `LockView.qml` chọn keypad PIN khi
  `OMARCHY_TOUCH_MODE=1`, còn nếu thiếu thì vẽ ô password (`fieldHeight > 0`,
  keypad ẩn). Bàn phím ảo wvkbd là layer surface **dưới** session-lock, nên
  không gõ được trên lock. `/tmp/qs-timing.sh` và `/tmp/qs-restart.sh` do
  người vận hành tạo **không export `OMARCHY_TOUCH_MODE=1`** → lock screen hiện
  ô password, đúng với báo cáo "đòi password, bấm Enter không thấy gì".
- **Giả thuyết thêm**: qs giữ `WlSessionLock` bị kill khi đang khoá; labwc vẫn
  ở trạng thái session-lock nhưng không còn lock surface/client để vẽ PIN. qs
  mới không biết mình đang bị khoá nên không vẽ LockView → màn đen, input chết.
- **Recovery**:
  1. Home/Power để đánh thức; nhập PIN **474601** (6 số). Không dùng password
     44 ký tự. Sai 5 lần → `pam_faillock` khoá 5 phút.
  2. Nếu keypad không hiện (chỉ có ô password): qs thiếu touch mode; đừng cố
     gõ. Khi có SSH/USB, chạy `scripts/ipad-session.sh restart-labwc` để session
     khởi động lại với `OMARCHY_TOUCH_MODE=1`.
  3. Nếu vẫn đen: `kill -TERM 577` (labwc). Wrapper
     `/usr/libexec/arch-ipad-login-session` sẽ restart labwc sau ~1 s; user
     manager/SSH không bị đụng. Không kill greetd, không `terminate-session`.
  4. Verify: `loginctl show-session c1 -p LockedHint`, `grim`, `ps -C qs,labwc`;
     chụp ảnh desktop.
- **Phòng ngừa**: không kill/restart qs khi màn hình đang khoá; mọi lần restart
  qs phải export `OMARCHY_TOUCH_MODE=1` (xem `scripts/ipad-session.sh`). Kiểm
  tra `qs ipc call lock status` trước; nếu cần restart, restart labwc hoặc
  unlock trước.
- **Kết quả 15:04 (đã verify)**: `scripts/ipad-session.sh restart-labwc` → labwc
  PID 17283, qs PID 17328; env qs có `OMARCHY_TOUCH_MODE=1`,
  `OMARCHY_START_LOCKED=0`; `qs ipc call lock status` trả
  `locked=false, sessionLocked=false, secure=false`; ảnh
  `logs/session-status-20261204-150449.png` là desktop. Pin 64%, temp 38.8°C.

### F23 — Đổi renderer labwc làm treo/thoát chậm (15:28–15:31)

- **Mục tiêu**: so sánh `WLR_RENDERER=pixman` với `gles2` trên cùng panel
  animation; cần dừng labwc cũ, giữ parent wrapper để không bị restart.
- **Đã làm**: lưu `/proc/<labwc>/environ`, `SIGSTOP` wrapper (PID 442),
  `SIGTERM` labwc cũ; sau 20 s vẫn thấy labwc, gửi `SIGKILL`; vẫn không thoát
  ngay. Script báo “old labwc did not exit”, restore resume wrapper.
- **Hậu quả**: vài giây không compositor; wrapper resume tạo labwc mới (PID
  36025), qs mới (36080), desktop trở lại. Không mất SSH/user manager.
- **Bài học**: labwc có thể ở trạng thái D-state/kẹt DRM khi thoát; `SIGKILL`
  không phá được D-state. Không dùng cách này để đổi renderer.
- **Cách an toàn hơn**: `labwc --exit` (exit sạch qua socket), hoặc test
  renderer trong một VT/session riêng, hoặc sửa login script + warm restart.
  Luôn có trap restore wrapper và kiểm tra `ps -o state` trước khi KILL.
- **Trạng thái**: chưa có số pixman; F23 chỉ ghi nhận phương pháp.

### F24 — Live swap pixman làm rơi session (15:50)

- **Mục tiêu**: chạy labwc pixman + foot, không qs, để đo frame/latency.
- **Cách làm**: backup `/usr/bin/labwc` → `.real`, cài wrapper đọc
  `/etc/omarchy-labwc-test.conf` (pixman, phần mềm, `XDG_CONFIG_HOME` tạm),
  `SIGTERM` labwc cũ (wrapper loop tự restart).
- **Kết quả**: labwc mới không start; wrapper loop thử 3 lần nhanh rồi exit;
  greetd chạy `omarchy-session-failed`; screen mất desktop. Log
  `/tmp/labwc-renderer.log` chỉ có dòng `labwc --version`, không có lỗi renderer.
- **Recovery F17**: `systemctl stop greetd`, `loginctl terminate-user greeter`,
  xoá `/run/greetd.run`/`/run/greetd-*.sock`, `systemctl start greetd`; session
  c5 trở lại, labwc 54280 (gles2), qs 54314 (unlocked), pin 70% Charging.
- **Bài học**: không thay compositor duy nhất đang chạy để test. Dùng **VT2**
  hoặc **nested compositor**, hoặc test trên image/RAM payload. Nếu buộc phải
  thay, phải có log labwc rõ ràng và phương án quay lại tức thì.
- **Trạng thái**: session ổn. Sau đó test **VT2** (không live-swap) chạy được
  labwc pixman + client 60 Hz: **~60 fps**, labwc 31% CPU/55 MB; pixman hợp lệ.
  Lỗi F24 là do phương pháp live-swap/wrapper, không phải pixman.

### F25 — checkm8 `sanity 6e` khi cài `--disk` từ DFU bẩn (19:40–19:46)

- **Bối cảnh**: `scripts/orchard-install-disk.sh` bản đầu chạy `orchard install
  --disk` trong user namespace, không có `--busy-cpu`/`--ibss`. Installer vào
  DFU, bắt đầu checkra1n.
- **Triệu chứng**: log `~/.cache/orchard/logs/2026-12-04-193920-cli.log`:
  - `PerformCheckm8(): Sanity check transfer failed, device busy or crashed? (6e)`
  - `Unable to perform checkm8: ffffffff`
  - Orchard thử lại mỗi 120 s; terminal hiện `Create your account` +
    `Your iPad is getting ready 4:18` nhưng không có install env.
- **Nguyên nhân đã biết**: DFU bẩn sau checkm8 thất bại; `scripts/clean-retry.sh`
  ghi rõ “A software port reset does not clear checkm8's dirty DFU state
  (sanity 6e)”. Cần tháo cáp ở đầu iPad / power-cycle và vào DFU sạch.
- **Fix**: dùng `scripts/orchard-stable.sh` (patch `/run` rule, không user
  namespace) + `--busy-cpu --ibss`; DFU sạch. Script
  `scripts/orchard-install-disk.sh` đã được sửa theo hướng này.
- **Không làm**: không kill process installer của user; user tự Ctrl-C.
- **Trạng thái**: installer cũ vẫn đang retry; chưa có disk image, chưa ghi
  iPad.

### F26 — Disk boot dừng ở boot runlevel vì `fsck` (20:20–20:25)

- **Bối cảnh**: `orchard launch --disk --busy-cpu --ibss` boot được v8 từ
  `ipad-work-disk.img`; iPad lên USB `05ac:1014 Orchard Linux`, serial console
  có login, nhưng SSH/USB network không lên.
- **Bằng chứng serial** (login `tablet`, không cần root):
  - `rc-status -a`: sysinit OK; **boot** dừng sau `modules`/`hwclock`:
    `fsck`, `seedrng`, `sysctl`, `bootmisc`, `hostname` đều `stopped`.
  - **default** toàn bộ `stopped`: dbus, networkmanager, bluetooth,
    orchard-usb, seatd, orchard-ssh, iio-sensor-proxy, local.
  - `ip addr`: chỉ `lo`, `sit0`, `usb0` DOWN; `sshd` stopped.
  - `dmesg` có `orchard-disk-usb: the computer is gone ...` rồi
    `session 2: the computer serves the disk` — disk server reconnect đúng lúc
    `fsck` chạy, làm fsck fail và kéo cả boot runlevel dừng.
- **Nguyên nhân**: `build.py` thêm `/etc/runlevels/boot/fsck` để check FAT
  `/boot`; trên disk served qua USB, fsck fail/reconnect làm OpenRC không chạy
  tiếp boot/default.
- **Fix**:
  - Đã bỏ block thêm `fsck` trong `build.py` cho release sau.
  - Với image v8 hiện có: xoá symlink `/etc/runlevels/boot/fsck` offline.
    Đã test trên bản copy `rootpart-fsck-test.img`:
    `debugfs -w -R 'unlink /etc/runlevels/boot/fsck'`, `e2fsck -fy`,
    `e2fsck -fn` **clean**; boot runlevel còn bootmisc/hostname/hwclock/
    modules/seedrng/sysctl/urandom.
  - Cần iPad tắt hẳn, stop launcher, patch image, rồi relaunch DFU.
- **Trạng thái**: iPad vẫn đang chạy image cũ (dịch vụ default stopped);
  chưa patch vì không được sửa image khi iPad còn mở.

### F27 — Boot vẫn dừng sau khi bỏ fsck: thiếu `localmount` (20:35)

- Sau khi xoá `/etc/runlevels/boot/fsck`, boot lại vẫn dừng:
  `modules`/`hwclock` started; `seedrng`, `sysctl`, `bootmisc`, `hostname`
  stopped; default vẫn stopped.
- Serial `rc-status -a` và `ps -ef` cho thấy labwc vẫn chạy từ autologin tty1,
  nhưng system services không chạy. `seedrng` có `need localmount`, trong khi
  `/etc/runlevels/boot` **không có `localmount`**. Đây là nguyên nhân gốc;
  fsck chỉ là dịch vụ đầu tiên gặp lỗi.
- Đã test trên bản copy `rootpart-localmount-test.img`:
  `debugfs -w -R 'symlink /etc/runlevels/boot/localmount /etc/init.d/localmount'`;
  `e2fsck -fn` clean. `build.py` boot runlevel đã thêm `localmount`.
- Trạng thái: image đang chạy chưa có `localmount`; cần iPad tắt hẳn, patch
  image, restart launcher, rồi vào DFU.

### F28 — `localmount` cần `fsck`; bỏ fsck làm boot vẫn dừng (20:45–20:52)

- Sau khi thêm `localmount`, boot vẫn dừng đúng tại `localmount`:
  `modules`/`hwclock` started; `localmount`, `seedrng`, `sysctl`, `bootmisc`,
  `hostname` stopped; default stopped.
- Serial `cat /etc/init.d/localmount` cho thấy:
  `depend() { need fsck root; ... }`.
  Vì đã bỏ `/etc/runlevels/boot/fsck`, `localmount` không thể start; kéo theo
  `seedrng` (`need localmount`) và toàn bộ boot/default.
- **Fix đã test trên copy** `rootpart-fsck-noop-test.img`:
  - thêm `/etc/init.d/ipad-work-fsck` no-op (start/stop trả 0, chỉ `ewarn`);
  - symlink `/etc/runlevels/boot/fsck -> /etc/init.d/ipad-work-fsck`;
  - `e2fsck -fn` clean.
  Như vậy `localmount` có dependency `fsck` nhưng không chạy fsck thật trên
  `/boot` (FAT trên disk served qua USB); root ext4 đã được check trên host.
- **Trạng thái**: image đang chạy chưa có no-op fsck; cần tắt iPad, patch, rồi
  relaunch DFU. Đây là blocker cuối cùng đã xác định cho boot runlevel.

### F29 — Userland Orchard/Omarchy là nút thắt; chuyển sang Arch tự phát triển (21:20)

- **Bối cảnh**: sau khi chứng minh boot chain/kernel/disk/USB/labwc chạy, phần
  còn lại là userland. Orchard/Omarchy dùng qs/Quickshell: panel ~5 fps,
  startup 60–90 s, RSS 180–295 MB, meta-package kéo Firefox/Folio/Omarchy shell.
- **Quyết định của người dùng**: không tiếp tục dùng userland Orchard/Omarchy;
  tự phát triển distro **Arch Linux ARM + systemd + labwc + ipad-work**.
- **Giữ lại**: Orchard boot chain/kernel/DTB/firmware/GPU như dependency
  hardware có pin SHA-256; không tự viết BootROM/iBSS/iBEC/m1n1.
- **Không phải lỗi hardware/kernel**: kernel, DTB, GPU, touch, Wi-Fi đã có bằng
  chứng chạy trên Omarchy; lỗi nằm ở shell/userland.
- **Fallback**: `ipad-work-disk-v9.img` (Alpine + no-op fsck + localmount) đã
  tạo, `e2fsck -fn` clean; release v8 và IPSW vẫn còn.
- **Trạng thái**: đang build rootfs Arch; chưa có image/hardware test.

### F30 — Build Arch trên host x86_64: pacman 7, gpg-agent, hook, sysusers (21:20–22:00)

- **Bối cảnh**: dựng rootfs Arch Linux ARM aarch64 trên host x86_64, không root,
  dùng `proot -0 -q qemu-aarch64-static`.
- **Lỗi 1 — `pacman-key --init` treo**: `gpg-agent --daemon` dưới proot/qemu
  không trả về; `pacman-key` đứng ở `/dev/fd/63`/gpg-agent. **Fix**: chạy
  `pacman-key --init`/`--populate archlinuxarm` bằng container Arch x86_64
  (native gpg), mount `etc/pacman.d/gnupg`; build dùng `SigLevel = Never` để
  pacman không gọi gpg-agent.
- **Lỗi 2 — pacman 7 sandbox**: `restricting filesystem access failed because
  Landlock is not supported` + `switching to sandbox user 'root' failed`.
  **Fix**: `DownloadUser = root`, `DisableSandboxFilesystem`,
  `DisableSandboxSyscalls`.
- **Lỗi 3 — post-transaction hook dưới proot**: `systemd-tmpfiles`/keyring hook
  chạy vào host `/run`/`/etc`, tạo path lạ và làm proot assert. **Fix**:
  `--noscriptlet`, tạm chuyển hook dir, chạy bù `systemd-sysusers`, `ldconfig`,
  `ssh-keygen -A`.
- **Lỗi 4 — sysusers không ghi `/etc/passwd`/`group`**: chỉ shadow/gshadow có
  entry; `pwck`/`grpck` báo thiếu. **Fix**: chạy `systemd-sysusers` bằng
  container x86_64; thêm `tablet` UID/GID 1000, xoá user `alarm` mặc định; sửa
  tay passwd/group/shadow/gshadow; `pwck`/`grpck` (container) pass.
- **Lỗi 5 — file do host root sở hữu**: keyring do container tạo thành root,
  namespace `chown -R 0:0` báo `Operation not permitted`. **Fix**:
  `docker run ... chown -R 1000:100 /mnt` trước khi vào namespace.
- **Lỗi 6 — `systemd-tmpfiles --root` dưới qemu**: báo `/proc/ is not mounted`
  dù đã bind; không tạo service dir. **Quyết định**: bỏ qua ở build; để
  `systemd-tmpfiles-setup` lúc boot tạo/chown `/var/lib/*`.
- **Kết quả**: image Arch dựng xong, `e2fsck -fn` clean; chưa test hardware.

### F31 — v3: NBD write kẹt + checkm8 không re-enumerate được (2026-12-05 00:00–03:57)

- **Cập nhật 2026-12-05 19:10:** 7.3.7 là **false lead**; `-110` cũng có trên
  7.3.6 (boot `-5`, 04/12 05:52) và boot đó vẫn pwned 06:58. Yếu tố chính là
  replug timing + link vật lý. Sau m1n1, gadget 1014 phải có
  `bConfigurationValue=1`; `autoprobe=0`/`--minimal` gây NBD flap. Dùng
  `--baseline`. [Chi tiết](KERNEL-7.3.7-REGRESSION.md)

- **Bối cảnh**: v3 Arch (I/O mitigation + touch fix) boot thử. Lần đầu lên
  login/text console nhưng USB NCM (`enp101s0f3u1` DOWN/NO-CARRIER) và serial
  getty không lên. Lần sau disk NBD kẹt write.
- **NBD stuck**: `block nbd0: Possible stuck request ... control
  (write@16260247552, 8192B)`, runtime >480 s; `nbd0` inflight `0 1`.
  `jbd2/nbd0p2`, `systemd-journald`, `systemd-timesyncd` kẹt D-state, SIGKILL
  không chết; iowait 97%, load 3.5. `nbd-timeout.service` chạy sau
  `local-fs.target` nên **không bảo vệ write lúc boot**. Fix đúng: đặt
  `NBD_ATTR_TIMEOUT=30` trong `kernel_attach()` của `orchard-disk-usb.c` rồi
  rebuild initrd.
- **Cập nhật offline**: source trong snapshot Orchard đã gửi giá trị 30 giây
  dưới dạng `uint64_t` trong `NBD_CMD_CONNECT`. Kiểm tra native C đã qua.
  Patch chưa có trong initramfs. Xem điều kiện build helper
  aarch64 và initramfs riêng ở [RUNBOOK-IPAD-BOOT.md](RUNBOOK-IPAD-BOOT.md).
- **Gaster/ibss**: sau checkm8 kernel báo `device firmware changed` → device
  re-enum `05ac:1227` → `unable to read config index 0 descriptor/start: -110`
  → `can't read configurations, error -110` → port power-cycle loop.
  Reproducible với MFI bound/unbound, `usbmuxd` stopped, `--port-reset 0`.
- **Checkra1n 0.1337.3**:
  - Launcher chờ udev; checkra1n tự enumerate DFU có sẵn **nếu interface
    `1-1:1.0` tồn tại**.
  - `apple-mfi-fastcharge` là `usb_device_driver` (`generic_subclass=1`). Khi
    bind, device có thể không có configuration/interface. Checkra1n đọc serial
    qua `.../1-1:1.0/../serial` → `ENOENT`, bỏ device, Orchard retry.
  - Blacklist trong `/run/modprobe.d` **không chặn autoload** khi DFU add;
    module vẫn load. Muốn sạch phải `modprobe -r` sau khi device đã enumerate.
  - Với DFU sạch + interface tồn tại: checkra1n đọc serial, vào checkm8, nhưng
    DFU async upload trả `EACCES (13)` / control transfer `-110`; sau USB reset
    của exploit device rơi khỏi bus và **không re-enumerate** (`lsusb` rỗng).
- **Kết luận**: không phải cáp/người dùng. Đây là trạng thái USB/xHCI host sau
  nhiều lần checkm8 + NBD. Khuyến nghị **reboot host** (reset xHCI) hoặc thử
  cổng USB khác; giữ iPad sạc đủ và DFU sạch.
- **Sau reboot**: cài lại rule 70 trong `/run/udev/rules.d` (tmpfs, mất khi
  reboot); **không** cài rule 71. Thử `--checkra1n --busy-cpu` trước, rồi
  `--ibss`; nếu v3 boot được, lấy serial log và xác nhận USB NCM.
- **Cập nhật 2026-12-05 13:03**: sau reboot, thiếu `udevadm trigger` làm
  device node vẫn `root:usbmux` không ACL; gaster không mở được USB. Sau khi
  trigger, gaster mở device và pwn được (`device firmware changed`), nhưng
  re-enumerate vẫn `-110` trên controller `65:00.3` (bus 1, port 2). Đã dừng.
  Đây là blocker USB re-enumeration sau checkm8, không phải image/helper.
- **Đối chiếu 13:10**: log boot thành công dùng Orchard 0.3.16 với port-reset
  mặc định 10 s (`USB port reset: waiting 10.0 s` → device tự quay lại sau
  0.1–0.3 s → `Stage PATCH` → `Now you can boot untrusted images`). Các lần
  thử gần đây dùng `--port-reset 0`, tắt monitor này. Đây là khác biệt chính;
  lần tới không truyền `--port-reset 0`.
- **Cập nhật 2026-12-05 14:37 — root cause thật**: Orchard 0.3.16 stock có
  lỗi ở `launch --disk`: `disk_launch::launch()` không khởi động run log, nên
  `--log` bị bỏ qua và `ibss::start` không tạo `replug::Watcher` (chỉ tạo khi
  `runlog::path()` có). Vì vậy các lần `--disk` trước đây **không hề có**
  port-reset monitor; kernel USB core tự reset cổng khi enumerate lỗi.
- Timeline 14:24–14:27: kernel reset 14:24:56, disconnect 14:24:59, device 17
  `1227` lúc 14:25:00, reset 14:25:15, device 18 **`1281`** lúc 14:25:18.
  Gaster timeout 14:26:47; user replug 14:26:54 và 14:27:09 — sau timeout và
  device đã Recovery, nên vẫn `1281`. Replug Recovery không đưa về DFU.
- Fix: build `OrchardLinux/tools@2cc109fa3ad7` với `disk_launch` mở run log
  (`--log` nếu có) + `capture_stderr(true)`, và rule path `/run/udev/...`.
  Binary `~/.local/bin/orchard-disklog` SHA-256 `beb8d7a1…`; dùng qua
  `ORCHARD_PATCHED=...`. Bằng chứng: stock `--list --log` không tạo file;
  bản sửa tạo file. Chi tiết: `docs/DISK-LAUNCH-LOG-FIX.md`.
- **Cập nhật 2026-12-05 14:50 — boot Orchard reference**: một launcher, DFU
  `1227`/`IBFL:1C`. PATCH `ret: true` lúc 8,2 s; device drop 8,6 s.
  Port-reset monitor chạy đúng nhưng chờ 10 s, reset cổng 3 lần (20,6 /
  26,2 / 31,8 s); mỗi lần device quay lại **Recovery `1281`**, không phải
  DFU. Gaster timeout 120,1 s. Log:
  `logs/orchard-reference-attempt-20261205-145044.log`.
- **Kết luận**: checkm8 qua RESET/SETUP/SPRAY/PATCH; nút thắt là cửa sổ
  pwned DFU 0,1–0,3 s sau PATCH. Port-reset 10 s quá muộn và tạo vòng
  Recovery. Chưa thử replug tay đúng lúc PATCH + giữ Home. **Pin đã loại
  trừ** (Orchard boot thành công ở 20%, hiện 60%); nghi ngờ còn lại là host
  USB/xHCI và timing. Tài liệu đầy đủ:
  `docs/ORCHARD-REFERENCE-FLOW.md`.
- **Cập nhật 2026-12-05 15:06 — khác biệt với lần cài thành công**: wrapper
  `scripts/ibss-install-pty.sh` của lần cài 2026-12-04 chạy
  `rmmod apple_mfi_fastcharge` (+ udev reload/trigger) ngay sau DFU, trước
  gaster. Các lần launch hôm nay không làm vậy; `lsmod` có
  `apple_mfi_fastcharge` và driver link `1-1 -> apple-mfi-fastcharge`.
  Kernel log: `usbfs: process ... did not claim interface 0 before use`.
- Đã thêm check driver-bind vào preflight; đã tạo `scripts/boot-ipad.sh` để
  gom rule 70, stop `usbmuxd`, chờ DFU, block auto-load MFi
  (`/run/modprobe.d/99-orchard-no-mfi.conf`), unload/unbind, preflight,
  chống launcher trùng, chạy một lần và log live. Dùng script thay vì chạy
  lẻ. Chi tiết: `docs/ORCHARD-REFERENCE-FLOW.md` mục 4.3/5.0.
- **Cập nhật 15:21**: `modprobe -r` + `install /bin/false` +
  `drivers_autoprobe=0` vẫn không đủ: udev reload/bind lại trước preflight.
  Script thêm watcher root unbind `apple-mfi-fastcharge` mỗi 100 ms trong
  lúc gaster; preflight chạy với `ORCHARD_ALLOW_MFI=1`, sau đó script kiểm
  tra driver link lần cuối trước launch.
