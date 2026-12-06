# Ổn định Orchard trên iPad Air 1 (j71)

Mục tiêu: biến chuỗi boot/recovery hiện tại thành **quy trình lặp lại được**, trước
khi nghĩ đến image/Rust. Tài liệu failure chi tiết: [`FAILURES.md`](FAILURES.md).

## 1. Trạng thái hiện tại

- Rootfs sạch (`e2fsck -fn`), boot entry/PARTUUID/kernel/initrd/DTB nguyên vẹn.
- Full desktop Omarchy đang chạy; **GPU PowerVR A7 experimental đã bật**:
  `gpu-probe` PASS, login script chọn `WLR_RENDERER=gles2` +
  `WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128`. Chi tiết: [`GPU.md`](GPU.md).
- qs ~230 MB / ~12.9% CPU sau ổn định; labwc ~50 MB; RAM ~769 MB used.
  Desktop GPU mất ~2 phút mới hiện (qs/Zink startup).
- SSH qua Wi-Fi `192.168.1.104` + tmux hoạt động; mosh client chưa pass.
- **Pin 16%, Discharging, −1.37 A**, laptop USB chỉ cấp 500 mA. Blocker: phải
  dùng sạc tường 12 W, không test nặng/DFU dưới 40%.
- Boot hiện tại vào desktop (software) rồi bật GPU runtime; **chưa cold boot lại
  với `modprobe.d`** — đây là gate 3/3 tiếp theo.
- Warm restart vẫn không dùng làm recovery; chỉ cold boot qua DFU.

## 2. Host setup (một lần)

NixOS có `/etc/udev/rules.d` read-only; Orchard 0.3.16 chỉ kiểm tra `/etc`. Đã có:

- `/run/udev/rules.d/70-orchard-installer.rules` (rule đúng, udev đã load).
- `scripts/orchard-stable.sh`: wrapper tự:
  - patch bản copy `orchard` → `orchard-patched` (đổi `/etc` → `/run`, cùng độ dài);
  - kiểm tra rule `/run`;
  - xoá host key RAM cũ trước lệnh `--ram`;
  - set `LD_LIBRARY_PATH` cho gaster.
- Kiểm tra: `scripts/orchard-stable.sh doctor` → **USB access ready**.

Từ nay dùng `scripts/orchard-stable.sh` thay cho `orchard` trên host này.

## 3. Cold boot chuẩn

Điều kiện:
- pin **≥ 40%** hoặc đang `Charging` net dương;
- cáp USB data nối laptop;
- nếu không có hub có nguồn, **không** cắm sạc cùng lúc với data (iPad chỉ có 1 cổng).

Các bước:
1. Giữ **Power ~10s** cho tắt hẳn.
2. Giữ **Power 3s** → giữ nguyên, nhấn giữ **Home 10s** → thả Power, giữ Home 5s.
3. Kiểm tra host thấy `05ac:1227`.
4. Chạy:
   ```sh
   scripts/orchard-stable.sh launch --ibss --wait 300 --busy-cpu \
     --log logs/launch-ibss.log
   ```
5. Chờ `05ac:4145` + SSH:
   ```sh
   ssh -F /dev/null -i ~/.cache/orchard/private/ssh/id_ed25519 \
     -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no \
     tablet@172.16.42.1 'uname -a'
   ```
6. Chỉ coi là pass khi lặp lại **3/3 lần**.

## 4. Nếu USB không lên sau launch

Thứ tự kiểm tra, **không DFU lại ngay**:

1. **Nhìn màn hình iPad**:
   - Omarchy desktop → hệ đã boot; vấn đề USB gadget/charger role.
   - boot log/kernel panic → installed kernel/initrd; cần cold boot lại sau khi sạc.
   - đen hoàn toàn → có thể treo; cần cold boot.
2. **Rút charger** khỏi iPad/hub (nếu đang cắm), cắm lại cáp data; xem host có
   `05ac:4145` không. `dmesg` từng báo `USB data held off (charger/role)`.
3. Nếu host chỉ thấy `1209:316d` (m1n1) rồi mất → kernel chưa lên.
4. Nếu host không thấy gì → kiểm tra cáp/port; không lặp DFU khi pin < 40%.

## 5. Recovery RAM payload chuẩn

```sh
scripts/orchard-stable.sh run hardware-check --device j71 --ibss \
  --wait 300 --busy-cpu --log logs/ram-recovery.log
```

Sau khi RAM payload lên:
- `scripts/orchard-stable.sh exec --host 172.16.42.1 --ram -- uname -a`
  (wrapper tự xoá host key RAM cũ).
- Mount rootfs:
  ```sh
  blockdev --setrw /dev/asp0n1
  mount -t ext4 /dev/asp0n1p2 /mnt/root
  ```
- Sửa password/polkit. Warm restart chỉ dùng để thoát RAM payload **khi không cần
  USB trở lại**; đã thử 2 lần (trước và sau fsck) đều không mang USB `4145` trở lại.
  Nếu cần hệ cài đặt hoạt động: cold boot chuẩn (mục 3).

## 6. Cổng ổn định (phải pass trước khi làm image/Rust)

- [ ] Cold boot installed system **3/3**, USB `1014` (hoặc PID hiện hành) + SSH.
      Đã **1/3** với GPU (boot 10:03, `GPU desktop (cached)`).
- [x] Warm restart: **không dùng** làm recovery (đã fail 2 lần); cold boot là chuẩn.
- [ ] Recovery RAM payload **2/2**, không lỗi host key/boot entry.
- [x] `sudo` bằng password mới hoạt động.
- [x] Wi-Fi connect + SSH qua Wi-Fi; `ssh/tmux` có trên iPad.
- [ ] `mosh` client pass (server đã chạy; SSH+tmux là fallback).
- [ ] Touch + gesture hoạt động trên desktop GPU (chưa test đủ).
- [ ] GPU desktop ổn định 3/3, không fault/hang; fallback software đã kiểm chứng.
- [ ] Pin ≥ 40% và sạc net dương khi idle/desktop (sạc tường).
- [ ] Backup `/home/tablet` + config; IPSW còn ký.

## 7. Quy tắc an toàn

- Không DFU/launch lặp lại khi chưa rõ màn hình/pin; mỗi lần chỉ đổi một biến.
- Không flash/cài image mới dưới 40% pin.
- Không sửa BootROM/iBSS/iBEC/m1n1/kernel; chỉ userland/rootfs.
- Giữ Omarchy A release index + IPSW để rollback.
- Ghi log mọi lần boot/recovery vào `logs/`.
