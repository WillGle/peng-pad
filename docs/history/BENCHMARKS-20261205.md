# Benchmark `peng-pad` (Arch Linux ARM) — 2026-12-05

> **Tóm tắt:** phần cứng và các bài kiểm tra CPU/RAM/storage đều **PASS** trên
> `peng-pad`; không có mismatch, không panic, nhiệt độ tối đa 34 °C. Nút thắt
> hiện tại là **NBD qua USB** (~28–33 MB/s) và **GPU không có driver dùng được**
> trong boot này. Boot time `systemd-analyze` bị skew bởi 999 s chờ NBD lúc
> 19:14, không phải boot bình thường.

## 0. Thông tin phiên đo

| Trường | Giá trị |
|---|---|
| Thiết bị | iPad Air 1, `iPad4,1`, board `j71`, A7 S5L8960X |
| RAM | 932 MiB |
| Guest OS | `peng-pad` (Arch Linux ARM), kernel `7.3.0-rc1-orchard-apple-4k` |
| Boot | host-backed NBD, image `ipad-work-arch-disk-v3.img` |
| Host | NixOS 7.3.6, kernel 7.3.6, USB NCM `172.16.42.2/30` |
| Orchard | `orchard 0.3.15` (`orchard-disklog`), PID 160263 |
| Thời gian đo | 2026-12-05 19:37–19:48 +07 |
| Trạng thái pin | 98 %, Discharging, ~4.22 V, health Good |

### TL;DR

| Nhóm | Kết quả |
|---|---|
| Baseline | PASS; 0 failed units; GPU chỉ có `card0`, không có render node |
| CPU stress | PASS; hash SHA-256 khớp; 4 round/60 s (xem caveat) |
| RAM | PASS; 128 MiB × 2 pass, không mismatch |
| Storage | PASS; hash khớp; NBD write 5.15 s, read 0.31 s (cache) |
| NBD raw | write **28.0 MB/s**, read O_DIRECT **33.4 MB/s**, cached 2.1 GB/s |
| CPU crypto | SHA-256 **712 MB/s** (1 core) / **1.40 GB/s** (2 core); AES-256-CBC **411 / 808 MB/s** |
| Network | ping avg **2.0 ms**; SSH mux RTT **28–33 ms**; SCP **~23 MiB/s** |
| Display | `grim` 1536×2048: **293–324 ms**; labwc/waybar chạy software |
| GPU | ❌ `powervr ... Unsupported GPU!`; chỉ simple-framebuffer |
| Boot | userspace **9.757 s**; kernel 16 min 40 s gồm 999 s chờ NBD |
| Kết luận | Hardware healthy; NBD là bottleneck; Wi-Fi/GPU chưa dùng được |

---

## 1. Tài liệu và log đã lưu trữ

Không có một tài liệu benchmark tổng hợp duy nhất trước đây; kết quả nằm rải
trong các tài liệu và log sau:

| Nội dung | Tài liệu / log | Ghi chú |
|---|---|---|
| Stress CPU/RAM/storage 2026-12-04 | `scripts/hwcheck-stress.sh`, `logs/hwcheck-stress-20261204-075429.log` | Bài gốc đang được lặp lại trong tài liệu này |
| Bảng kết quả stress | `docs/GOAL.md` §2 | CPU 8 round, storage 2.75 s/0.30 s |
| Baseline desktop / memory | `logs/hwcheck-auto-20261204-075101.log`, `docs/DEVICE.md` §4 | qs + Firefox: 804 MB used, 1023 MB swap |
| So sánh qs/Firefox/omactivity | `logs/hwcheck-compare-20261204-075240.log` | qs off: 399 MB used, 336 MB swap, 452 MB free |
| Hiệu năng desktop/GPU | `docs/TEST-PLAN.md` §10–17, `docs/DEVICE.md` §4 | qs ~5 fps; labwc+foot ~60 fps; GPU thử nghiệm |
| Display/frame/latency | `docs/OPTIMIZATION.md` §7, `docs/FRAME-JANK-PROFILING.md` | framebuffer ~2.06 GB/s; grim 1.5–1.6 s |
| GPU PowerVR | `docs/GPU.md`, `docs/TEST-PLAN.md` §10 | `powervr.exp_hw_support=1`, zink |
| Danh tính thiết bị | `docs/DEVICE.md` §1 | iPad4,1 / j71 / A7 |
| Lịch sử boot | `docs/EXPERIMENT-NOTES-20261205.md`, `docs/KERNEL-7.3.7-REGRESSION.md` | Boot host-backed 18:57, bind 19:14 |

Các log cũ vẫn còn nguyên trong `logs/`; tài liệu này là bản tổng hợp đầu tiên
cho lần chạy trên `peng-pad`.

---

## 2. Phương pháp và caveat

- Dùng lại đúng `scripts/hwcheck-stress.sh` của lần đo 2026-12-04: CPU SHA-256
  32 MiB × 2 process trong 60 s, RAM 128 MiB × 2, storage 128 MiB
  write + fsync + read + SHA-256, monitor nhiệt/xung/pin mỗi 2 s.
- Chạy qua SSH bằng user `tablet`; log guest:
  `/home/tablet/hwcheck-stress-20261205-193740.log`.
- **Storage hiện tại là NBD, không phải bộ nhớ trong.** Internal `asp0n1` đang
  là APFS 14.9 GB (iPadOS đã restore), nên không thể lặp lại bài đo ext4 nội bộ
  ngày 2026-12-04. Các số storage dưới đây là NBD qua USB.
- Image hiện tại là labwc + foot + waybar, **không có qs/Firefox/omactivity**;
  baseline memory không so trực tiếp được với baseline desktop Omarchy cũ.
- `systemd-analyze` của boot hiện tại gồm **999 s chờ NBD** sau khi gadget 1014
  được bind tay lúc 19:14. Đây là artifact của lần boot đó, không phải boot
  bình thường.
- GPU: boot này không bật `powervr.exp_hw_support=1`; driver báo unsupported,
  chỉ có `/dev/dri/card0` simple-framebuffer. Không có render node.
- Wi-Fi: driver/firmware `brcmfmac43241-j71-usb` đã nạp, `wlan0` DOWN, chưa có
  profile; toàn bộ network bench đi qua USB NCM.
- Pin 98 %, nhưng đang Discharging; bài test ngắn, chưa chạm ngưỡng an toàn
  (capacity < 20 % hoặc temp > 45 °C).

---

## 3. Kết quả

### 3.1 Baseline hệ thống

| Mục | Giá trị |
|---|---|
| Hostname / OS | `peng-pad`, `peng-pad (Arch Linux ARM)` |
| Kernel | `7.3.0-rc1-orchard-apple-4k` aarch64 |
| Uptime lúc đo | 39 phút |
| Root | `/dev/nbd0p2` ext4 29 GB, 2.2 GB used, 26 GB free |
| Boot | `/dev/nbd0p1` vfat 1 GB, 11 MB used |
| Internal storage | `asp0n1` 14.9 GB **APFS** (iPadOS), không mount |
| RAM | 932 MiB total, **622 MiB used**, 111 MiB free, 310 MiB available |
| Swap | zram0 932 MiB, **0 B used** |
| CPU | 2×, governor `schedutil`, 1392/1392 MHz idle |
| Thermal | battery zone 32.4 °C |
| Battery | 98 %, Discharging, 4.224 V, −181 mA, health Good, 1155 cycles |
| Failed units | 0 |
| GPU | `powervr ... Unsupported GPU! Set 'exp_hw_support'`; chỉ `card0` |
| Wi-Fi | `brcmfmac` loaded, firmware BCM4324/1, `wlan0` DOWN |

Không có failed unit. Các dòng lỗi không fatal trong journal: `OF: Bad cell
count ... pmic@3c`, `crypto_user` missing, `asp0n*` scheduler write bị busy,
`powervr` unsupported, `i2c-apple ... NACK`, `tsl2583_probe` fail. Đây là các
vấn đề driver/board đã biết, không phải lỗi mới của bài bench.

### 3.2 Stress CPU / RAM / storage

Log gốc: `logs/hwcheck-stress-20261205-193740.log`.

| Bài | Kết quả | Số đo |
|---|---|---|
| CPU SHA-256 32 MiB, 2 process, 60 s | **PASS** | 4 round; tất cả hash khớp expected `b1ef2080…5783` |
| RAM 128 MiB × 2 | **PASS** | `RAM pass 0 OK`, `RAM pass 1 OK` |
| Storage 128 MiB write + fsync + read | **PASS** | `write_s=5.15`, `read_s=0.31`, hash khớp `31e32b9f…296e` |
| Nhiệt | An toàn | 32.4 → 34.0 °C, max 34.0 °C |
| Xung CPU | Throttle nhẹ dưới tải | 1392 → 1128 MHz; min 1128 MHz |
| Pin dưới tải | Không tắt máy | 98 %, −252 mA → −1.012 A; 4.219 → 4.169 V |
| Load | 1.80 max | Không panic, không I/O error |
| dmesg errors | 0 | Theo bộ đếm của script |

**Caveat CPU round:** 4 round ít hơn 8 round của lần 2026-12-04, nhưng đây
**không phải phép đo CPU throughput sạch**. Đo trực tiếp cho thấy phần tốn thời
gian nhất là tạo buffer Python, không phải SHA-256:

```text
buf_gen_s=16.383      # tạo 32 MiB bằng generator expression
first_hash_s=0.049    # SHA-256 một lần
ten_hashes_s=0.481    # SHA-256 mười lần
```

Vì vậy round count phụ thuộc mạnh vào Python/userland. Bài CPU của script là
kiểm tra **correctness** (hash khớp), không phải benchmark CPU. Dùng
`openssl speed` ở §3.3 để so hiệu năng crypto.

### 3.3 CPU crypto và nén

Log: `logs/bench-cpu-20261205-194000.log`,
`logs/bench-cpu-multi2-20261205-194500.log`.

| Bài | 1 core | 2 core |
|---|---:|---:|
| `openssl speed -evp sha256` (16 KiB block) | **712.7 MB/s** | **1.400 GB/s** |
| `openssl speed -evp aes-256-cbc` (16 KiB block) | **411.5 MB/s** | **807.8 MB/s** |

Scale 2 core ~1.96× cho cả hai, phù hợp 2× Cyclone.

Nén 64 MiB dữ liệu ngẫu nhiên trong `/dev/shm`:

| Bài | Thời gian | Throughput | Ghi chú |
|---|---:|---:|---|
| `zstd -1 -T2` | 0.236 s | ~271 MiB/s | Output ~65 MiB vì random không nén được |
| `xz -1 -T2` | 30.779 s | ~2.1 MiB/s | xz chậm hơn nhiều, đúng kỳ vọng |

### 3.4 Storage / NBD

Log: `logs/bench-io-20261205-194000.log`.

| Bài | Kết quả |
|---|---|
| NBD write 128 MiB + fsync | 4.797 s → **28.0 MB/s** |
| NBD read 128 MiB `iflag=direct` | 4.015 s → **33.4 MB/s** |
| NBD read 128 MiB page cache | 0.064 s → **2.1 GB/s** (cache) |
| `/dev/shm` write 128 MiB | 0.149 s → **898 MB/s** |
| Stress script write (Python) | 5.15 s cho 128 MiB → **~24.8 MiB/s** |
| Internal storage cũ (2026-12-04) | 2.75 s cho 128 MiB → **~46 MiB/s** |

NBD read/write ~28–33 MB/s là giới hạn thực tế của đường USB + NBD + Orchard
hiện tại. Con số 2.1 GB/s chỉ là page cache, không phải đọc thiết bị.

Độ ổn định: trong toàn bộ bài bench (hàng trăm MiB I/O NBD), log Orchard vẫn
dừng ở `19:14:14` với dòng cuối `The system has its disk`; **không có
`connection dropped` mới**. Đây là bằng chứng bổ sung rằng lỗi flap đã được
xử lý bằng cấu hình gadget, không chỉ tạm thời khi boot.

### 3.5 Network — USB NCM

Log: `logs/bench-network-20261205-194800.log`.

| Bài | Kết quả |
|---|---|
| Ping 50 gói, 0.2 s | 0 % loss; min/avg/max = **1.81 / 2.17 / 4.82 ms** |
| SSH mux RTT (10 lần) | **28–33 ms** sau lần đầu; lần đầu ~349 ms (KEX/auth) |
| SSH connection mới | ~285 ms (phần lớn là KEX/auth, không phải RTT mạng) |
| SCP guest → host 64 MiB | 2.710 s → **~23.6 MiB/s** (~24.8 MB/s) |
| Link USB | 480 Mbps (`lsusb -t`) |
| Wi-Fi | Chưa test; `wlan0` DOWN |

Bài cài đặt 2026-12-04 stream 765.1 MB trong 69.6 s (~11 MB/s) trên stack
Orchard/Omarchy; SCP hiện tại nhanh hơn nhưng khác direction/stack, không so
trực tiếp.

### 3.6 Display / GPU

Log: `logs/bench-display-boot-20261205-194000.log`.

| Bài | Kết quả |
|---|---|
| `grim` 1536×2048 | 324 / 293 / 303 ms (trung bình ~307 ms) |
| Framebuffer | 1536×2048, 32 bpp, simple-framebuffer |
| GPU driver | `powervr ... Unsupported GPU! Set 'exp_hw_support'`; `-ENODEV` |
| DRM nodes | Chỉ `/dev/dri/card0`; **không có** `renderD128` |
| labwc | 77.7 MB RSS, 0.3 % CPU |
| waybar | 69.6 MB RSS, 0.1 % CPU |
| foot (main) | 39.1 MB RSS, 0.0 % CPU |
| xdg-desktop-portal | 41.4 MB RSS |
| wireplumber | 36.5 MB RSS |
| NetworkManager | 34.6 MB RSS |

`grim` hiện nhanh hơn nhiều so với 1.5–1.6 s của lần đo Orchard OS, nhưng bối
cảnh khác: simple-framebuffer + labwc pixman, không có qs/Zink. Không kết luận
GPU tốt hơn.

### 3.7 Boot time

| Bài | Kết quả |
|---|---|
| `systemd-analyze` | **16 min 40.553 s kernel + 9.757 s userspace** |
| Graphical target | 9.730 s userspace |
| `dev-nbd0p2.device` | 2.777 s |
| `systemd-modules-load` | 2.091 s |
| `NetworkManager` | 1.595 s |
| `iio-sensor-proxy` | 1.002 s |
| `orchard-a7-wifi` | 962 ms |

**Quan trọng:** 16 min 40 s kernel không phải boot bình thường. Guest kernel
chạy từ 18:57:36 nhưng NBD chỉ attach ở mốc 999.07 s (19:14:15), ngay sau khi
bind gadget 1014 lúc 19:14:14. Root mount ở 1000.23 s, systemd vào userspace
sau đó. Vì vậy:

- Thời gian userspace thực tế: **9.757 s**.
- Thời gian chờ NBD: **999 s** — artifact của lần boot 18:56 dùng `--minimal`.
- Boot `--baseline` sạch (autoprobe=1 từ đầu) chưa được đo lại; kỳ vọng kernel
  vài giây + userspace ~10 s, không phải 16 phút.

---

## 4. So sánh trực tiếp với 2026-12-04 (Orchard OS)

| Chỉ số | 2026-12-04 (Orchard/Omarchy) | 2026-12-05 (`peng-pad`) | Ghi chú |
|---|---|---|---|
| CPU SHA-256 60 s | 8 round, PASS | 4 round, PASS | Round bị chi phối bởi Python buffer; không so được |
| RAM 128 MiB ×2 | PASS | PASS | Cùng script |
| Storage 128 MiB | write 2.75 s, read 0.30 s | write 5.15 s, read 0.31 s | Cũ: internal ext4; mới: NBD |
| Nhiệt | 35.6 → 38.5 °C | 32.4 → 34.0 °C | Pin/load khác |
| CPU freq | 1.392 → 1.128 GHz | 1.392 → 1.128 GHz | Giống nhau |
| Pin dưới tải | 29 %, −1.7 A, 3.695 V | 98 %, −1.012 A, 4.169 V | Không cùng điều kiện |
| Load max | 1.54 | 1.80 | Bài mới ngắn hơn |
| RAM baseline | 804 MB used, 1023 MB swap | 622 MB used, 0 swap | Desktop khác (qs/Firefox vs labwc/foot) |
| qs off | 399 MB used, 336 MB swap | N/A | Image không có qs |
| Display | labwc+foot ~60 fps; grim 1.5–1.6 s | grim ~0.3 s; simplefb | Khác compositor/GPU |
| GPU | Thử nghiệm được với `exp_hw_support=1` + zink | Không bật; driver từ chối | Cần reboot với flag để test |
| Boot | Cold boot mục tiêu <2 phút | userspace 9.8 s; kernel 16 min do NBD wait | Chưa đo cold boot sạch |

Kết luận so sánh: **không có bằng chứng regression phần cứng**. Các khác biệt
lớn đều giải thích được bằng môi trường: NBD thay internal storage, labwc/foot
thay qs/Firefox, battery/thermal khác, GPU flag khác.

---

## 5. Kết luận

1. **CPU/RAM/storage correctness: PASS.** Không mismatch, không I/O error,
   không panic; hash CPU và storage khớp.
2. **Nhiệt/an toàn: PASS.** 34 °C max, không throttle crash; pin 98 %.
3. **NBD là bottleneck rõ ràng:** ~28–33 MB/s cho I/O tuần tự; đọc cache
   2.1 GB/s chỉ là RAM.
4. **Network USB NCM tốt:** ping ~2 ms, SSH mux ~30 ms, SCP ~23 MiB/s.
5. **GPU chưa dùng được trong boot này:** chỉ simple-framebuffer, không render
   node; muốn test lại phải bật `powervr.exp_hw_support=1` như tài liệu cũ.
6. **Boot time chưa đại diện:** 999 s chờ NBD là artifact; userspace 9.757 s
   mới là phần có ý nghĩa.
7. **Tài liệu cũ có đủ nhưng phân tán:** stress trong `docs/GOAL.md` +
   `docs/TEST-PLAN.md`; desktop/GPU/display trong `docs/DEVICE.md`,
   `docs/OPTIMIZATION.md`, `docs/FRAME-JANK-PROFILING.md`, `docs/GPU.md`; log
   gốc trong `logs/hwcheck-*`. Tài liệu này là bản tổng hợp đầu tiên.

---

## 6. Cách tái lập

```sh
# 1. Stress chuẩn (CPU/RAM/storage/thermal)
scp -i ~/.cache/orchard/private/ssh/id_ed25519 \
  scripts/hwcheck-stress.sh tablet@172.16.42.1:/tmp/
ssh -i ~/.cache/orchard/private/ssh/id_ed25519 \
  tablet@172.16.42.1 'bash /tmp/hwcheck-stress.sh'

# 2. Baseline read-only
scp -i ~/.cache/orchard/private/ssh/id_ed25519 \
  scripts/hwcheck-baseline.sh tablet@172.16.42.1:/tmp/
ssh -i ~/.cache/orchard/private/ssh/id_ed25519 \
  tablet@172.16.42.1 'bash /tmp/hwcheck-baseline.sh'

# 3. CPU crypto
ssh -i ~/.cache/orchard/private/ssh/id_ed25519 tablet@172.16.42.1 \
  'openssl speed -evp sha256 -seconds 10; \
   openssl speed -multi 2 -evp sha256 -seconds 10'

# 4. NBD I/O
ssh -i ~/.cache/orchard/private/ssh/id_ed25519 tablet@172.16.42.1 \
  'dd if=/dev/zero of=/home/tablet/nbdbench.bin bs=1M count=128 conv=fsync; \
   dd if=/home/tablet/nbdbench.bin of=/dev/null bs=1M iflag=direct; \
   rm -f /home/tablet/nbdbench.bin'

# 5. Network
ping -c 50 -i 0.2 172.16.42.1
# SSH mux + scp: xem logs/bench-network-20261205-194800.log

# 6. Display/boot
ssh -i ~/.cache/orchard/private/ssh/id_ed25519 tablet@172.16.42.1 \
  'systemd-analyze; systemd-analyze blame | head; \
   grim /tmp/grim.png; ls -l /dev/dri; dmesg | grep -i powervr'
```

---

## 7. Log gốc

| Log | Nội dung |
|---|---|
| `logs/hwcheck-baseline-20261205-193720.log` | Baseline đầy đủ (491 dòng) |
| `logs/hwcheck-stress-20261205-193740.log` | Stress gốc trên guest |
| `logs/hwcheck-stress-20261205-193800.log` | Bản tee trên host (trùng) |
| `logs/bench-cpu-20261205-194000.log` | OpenSSL SHA-256/AES + zstd/xz |
| `logs/bench-cpu-multi2-20261205-194500.log` | OpenSSL 2 core |
| `logs/bench-cpu-python-20261205-194300.log` | Python buffer/hash breakdown |
| `logs/bench-io-20261205-194000.log` | NBD + `/dev/shm` |
| `logs/bench-network-20261205-194800.log` | Ping, SSH mux, SCP |
| `logs/bench-display-boot-20261205-194000.log` | grim, systemd-analyze, GPU, top |
| `logs/hwcheck-stress-20261204-075429.log` | Bài gốc 2026-12-04 |
| `logs/hwcheck-auto-20261204-075101.log` | Baseline desktop cũ |
| `logs/hwcheck-compare-20261204-075240.log` | So sánh qs/Firefox cũ |

---

## 8. Việc nên làm tiếp

1. **Cold boot `--baseline`** 2–3 lần, đo DFU → SSH và `systemd-analyze` sạch
   để thay số 16 min 40 s bằng boot time thật.
2. **NBD throughput ổn định:** chạy lại 3 lần, đo cả 4 KiB/1 MiB random; nếu
   cần dùng `fio` thì phải cài (hiện chưa có).
3. **GPU:** thử boot với `powervr.exp_hw_support=1` + zink như `docs/GPU.md`;
   nếu có `glmark2`/`vulkaninfo` thì đo và so với 2026-12-04.
4. **Wi-Fi:** cấu hình profile, đo `iperf3`/`curl`; hiện `wlan0` DOWN.
5. **Internal storage:** chỉ đo lại sau khi cài Linux vào `asp0n1` — hiện là
   APFS/iPadOS, cần authorization riêng trước khi ghi.
6. **Thermal soak:** chạy tải 10–30 phút để xem throttle thực tế, vì bài 60 s
   chỉ chạm 34 °C.
7. **Touch latency dưới tải:** cần người thật tap; bài cũ có 618 event/300 s.

---

## 9. Liên kết

- [Device profile](../DEVICE.md)
- [Test plan](../TEST-PLAN.md)
- [Goal baseline](GOAL.md)
- [Optimization](OPTIMIZATION.md)
- [Frame jank profiling](FRAME-JANK-PROFILING.md)
- [GPU notes](GPU.md)
- [Boot success / NBD fix](KERNEL-7.3.7-REGRESSION.md)
- [Experiment notes 2026-12-05](EXPERIMENT-NOTES-20261205.md)
- [Agent handoff](../AGENT-PROMPT-IPAD-BOOT.md)
