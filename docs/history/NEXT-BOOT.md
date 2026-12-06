# Lần boot tiếp theo sau khi sạc (GPU + cold boot 3/3)

> Start with the [current agent handoff](../AGENT-PROMPT-IPAD-BOOT.md) for the live-state checks and low-memory Arch image. This page preserves earlier experiments and procedures.
>
> **2026-12-05 19:10:** the 7.3.7 correlation was a false lead; `-110` is
> transient and also occurs on 7.3.6. The pwn discriminator is replug timing.
> After m1n1, `05ac:1014` must show `bConfigurationValue=1`;
> `autoprobe=0`/`--minimal` leaves it unconfigured and causes the NBD flap.
> Use `--baseline` on 7.3.6.
> [Details](KERNEL-7.3.7-REGRESSION.md)

## 0. Blocker hiện tại

- iPad **không truy cập được qua SSH**; lần đo cuối: **16%, Discharging,
  −1.37 A**, laptop USB chỉ cấp 500 mA. Máy có thể đã tự tắt.
- **Cần sạc tường 12 W đến ≥40%** trước khi làm gì tiếp. Không DFU/test nặng
  dưới 40%.
- Sau khi sạc, cắm cáp USB data vào laptop để vào DFU.

## 1. Chuẩn bị host

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
scripts/orchard-stable.sh doctor   # USB access: ready
```

`scripts/wait-and-launch-recovery.sh` đã được sửa:
- nhận USB PID `1014` (installed system hiện tại) **hoặc** `4145`;
- log thêm `/dev/dri`, `journalctl -t omarchy-gpu-probe`, labwc/qs, pin;
- dừng trước khi cài package nếu pin <20%.

Kiểm tra cú pháp:

```sh
bash -n scripts/wait-and-launch-recovery.sh
```

## 2. Cold boot

1. Giữ **Power ~10 s** cho máy tắt hẳn (nếu đang tắt thì bỏ qua).
2. Giữ **Power 3 s** → giữ nguyên, nhấn giữ **Home 10 s** → thả Power, vẫn giữ
   Home 5 s.
3. Khi host thấy `05ac:1227`, chạy:

```sh
scripts/wait-and-launch-recovery.sh
```

Watcher sẽ tự `orchard launch --ibss`, chờ SSH, rồi log:
- USB PID (`1014`/`4145`);
- `/dev/dri` (`card0`, `card1`, `renderD128`);
- `omarchy-gpu-probe` (GPU desktop hay software fallback);
- labwc/qs và pin/current.

## 3. Kỳ vọng

- Nếu `/etc/modprobe.d/powervr-exp.conf` hoạt động: kernel log có
  `A7 GPU: CORE_REVISION ...`, login script log
  `GPU desktop after ...: GPU-PROBE PASS ...`.
- Nếu GPU fail: login script tự fallback `WLR_RENDERER=pixman`; desktop vẫn lên.
- Nếu USB chỉ có `1014` mà SSH chưa lên: chờ thêm; không DFU lại ngay.

## 4. Sau khi lên

1. Đo lại pin: `capacity`, `status`, `current_now`; chỉ test tiếp nếu ≥40%.
2. Test touch + gesture trên desktop GPU.
3. Tối ưu qs: animation/binding loop, cài `imagemagick` (magick), bỏ warning
   `hyprctl`; đo lại CPU/startup.
4. Cold boot **3/3**, recovery **2/2**, rồi mới kết luận distro.
