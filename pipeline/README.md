# Pipeline có stage — mỗi script một trách nhiệm

Chuỗi boot và cài nội bộ dùng **một** entry point duy nhất:

```sh
./pipeline/run.sh                 # boot
./pipeline/run.sh install         # cài nội bộ, sau khi boot đã BOOT_OK
```

Không có entry point thứ hai. `pipeline/stages/*.sh` là script nội bộ:
chúng từ chối chạy nếu không có `PIPELINE_LOCK_HELD=1` do `run.sh` export.
`scripts/boot-ipad.sh` chỉ là wrapper được stage `20-boot` gọi với guard
`PIPELINE_ENGINE_CALL=1`; chạy tay sẽ bị từ chối.

## Nguyên tắc

1. **Một lock:** mọi run thật giữ `state/pipeline.lock`. `--list` và
   `--status` chỉ đọc, không lấy lock, nên vẫn chạy được khi run khác đang giữ.
2. **Một checkpoint:** `state/pipeline-state.env` là nguồn sự thật cho cả
   boot và install. Không có state install thứ hai.
3. **Mỗi stage một trách nhiệm, một log, một cổng gate.** Stage fail dừng
   chuỗi; log và checkpoint được giữ. Không auto-retry.
4. **Gate tích luỹ:** `BOOT_OK`, `WIPE_OK`, `POWEROFF_OK`, `DFU2_OK`,
   `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`. Stage sau yêu cầu gate
   của stage trước; `--from` không bỏ qua gate.
5. **An toàn:** wipe/install cần `ALLOW_INTERNAL=1` trong môi trường **và**
   gõ `ERASE`. `PIPELINE_ASSUME_YES=1`/`--yes` chỉ bỏ prompt sẵn sàng vật lý,
   tuyệt đối không bỏ `ERASE`. Wipe chỉ chạm `/dev/asp0n1`.
6. **Không chạm iPad khi validate offline.** Mọi test trong tài liệu này
   chạy trên host hoặc bản copy tạm.

## Log convention

Mọi script dùng `lib/notify.sh`; level có nghĩa cố định:

| Level | Icon | Nghĩa |
|---|---|---|
| `ACTION` | `➜` | operator phải làm ngay: giữ Power, cắm/rút cáp, gõ `ERASE`, chạy lệnh |
| `STEP` | `•` | script đang tự làm việc |
| `INFO` | `ℹ` | ngữ cảnh/trạng thái, không cần làm gì |
| `WARN` | `!` | bất thường/rủi ro |
| `OK` | `✓` | bước đã xong |
| `FAIL` | `✗` | lỗi, chain dừng |
| `DEBUG` | `·` | chẩn đoán chỉ đọc |

Không đặt instruction vật lý hoặc lệnh operator vào `INFO`. Stage 50 dùng
`ACTION` cho “hold Power”, stage 70 dùng `ACTION` cho `ERASE`/PATCH, engine
dùng `ACTION` cho PATCH/replug.

Màu/icon tự bật khi stdout là terminal. `run.sh` giữ lựa chọn này khi stage
đi qua `tee`; `NOTIFY_COLOR=always|never` ép bật/tắt, `NO_COLOR=1` tắt màu.
Stage 70 tách TUI Orchard ra `logs/pipeline/.../70-install-console-*.log` để
terminal chỉ còn các dòng ACTION/INFO này.

## Chuỗi boot

| Stage | Trách nhiệm | Debug |
|---|---|---|
| `00-preflight` | Host, kit, image đã verify; chỉ đọc; không DFU/USB write | `debug/preflight.sh` |
| `10-dfu` | Cài rule 70, stop usbmuxd, chờ đúng một `05ac:1227`, ghi checkpoint | `debug/dfu.sh` |
| `20-boot` | Engine chạy preflight, xin stage 20 áp USB profile bằng sudo tại terminal, rồi gọi `scripts/boot-ipad.sh` **đúng một lần** (detached), chờ `05ac:1014` | `debug/processes.sh` |
| `30-guest-verify` | Thêm NCM `172.16.42.2/30`, SSH, root NBD khi `MODE=disk`, baseline, đặt `BOOT_OK` | `debug/guest.sh` |

`MODE=disk` dùng đúng ảnh đã verify:
`/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`
(32,000,000,000 bytes, SHA-256 trong `SHA256SUMS-v3`). Không có fallback
`low-memory`; ảnh khác phải truyền `--image` tường minh.

## Chuỗi install (gated)

| Stage | Trách nhiệm | Debug |
|---|---|---|
| `40-wipe` | Tự chạy install preflight, dry-run rồi wipe **chỉ** `/dev/asp0n1`; cần `ALLOW_INTERNAL=1` + `ERASE`; đặt `WIPE_OK` | `debug/guest.sh` |
| `50-poweroff` | Poweroff guest, dừng engine, xác nhận `05ac:1014` biến mất; đặt `POWEROFF_OK` | `debug/processes.sh` |
| `60-dfu` | DFU lần hai, đúng một `05ac:1227`; đặt `DFU2_OK` | `debug/dfu.sh` |
| `70-install` | Tự chạy install preflight, gõ `ERASE`, chạy installer một lần; TUI tách log riêng, PATCH/replug state-driven; đặt `INSTALL_OK` | `debug/processes.sh` |
| `80-boot-installed` | Dùng Linux đã boot, hoặc DFU → áp USB profile + `orchard-stable.sh launch --ibss` (in PATCH/replug); chờ SSH; đặt `INSTALLED_BOOT_OK` | `debug/processes.sh` |
| `90-verify` | Root `/dev/asp0n1p2`, `ID=omarchy`, không failed unit; đặt `VERIFY_OK` | `debug/guest.sh` |

Stage `80-boot-installed` **không** gọi `scripts/boot-ipad.sh` và không giả
định trạng thái sau install. Nếu không thấy `1014` hoặc `1227`, nó in đúng
câu **“đưa iPad về DFU rồi tiếp tục”** và chờ người vận hành.

## Lệnh thường dùng

```sh
./pipeline/run.sh --list                 # cả hai workflow + checkpoint + lock
./pipeline/run.sh --status               # chi tiết hơn, vẫn chỉ đọc
./pipeline/run.sh                        # boot: tiếp tục từ checkpoint
./pipeline/run.sh --from 10-dfu          # buộc chạy lại từ stage
./pipeline/run.sh --until 30-guest-verify
./pipeline/run.sh --new-run --mode disk  # run mới, ảnh verified mặc định
./pipeline/run.sh --new-run --mode disk --image /path/to/image.img

ALLOW_INTERNAL=1 ./pipeline/run.sh install
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 40-wipe
./pipeline/run.sh install --list         # chỉ xem stage install
./pipeline/run.sh --cleanup              # dừng engine của pipeline + phục hồi host
./pipeline/run.sh --cleanup-mfi          # chỉ phục hồi autoprobe/MFI block

./tests/run-all.sh --quick               # test chain: syntax + offline suite + preflight
./tests/run-all.sh                       # như trên, hash đầy đủ IPSW 2.8 GB
```

Bàn giao kiểm tra phần cứng: đọc mục **“Verification handoff”** trong
`docs/AGENT-PROMPT-IPAD-BOOT.md` trước khi chạm iPad.

`install` từ chối nếu checkpoint chưa có `BOOT_OK=1`, `MODE` không phải
`disk`, hoặc ảnh đã chọn không còn. `--new-run` chỉ dành cho boot.

Biến môi trường hữu ích: `DFU_WAIT_SECONDS`, `GUEST_WAIT_SECONDS`,
`BOOT_WAIT_SECONDS`, `POWEROFF_WAIT_SECONDS`, `MODE`, `IMAGE`, `PROFILE`,
`ALLOW_INTERNAL`, `PIPELINE_ASSUME_YES`.

## Fallback về DFU khi fail

Không retry mù. Giữ log/checkpoint, đưa iPad về trạng thái biết trước rồi
chạy lại đúng stage:

```sh
# 1. Dừng engine/launcher của pipeline và phục hồi autoprobe/MFI
./pipeline/run.sh --cleanup

# 2. Giữ Power 10-15 s cho iPad tắt hẳn, rồi vào DFU TỪ TRẠNG THÁI TẮT:
#    Power 3 s -> giữ thêm Home 10 s -> thả Power, giữ Home 5 s.
#    Không vào DFU từ recovery; Orchard sẽ coi đó là một lần khởi động mới.
#    Tại PATCH: không rút khi thiết bị còn hiện; chỉ rút/cắm một lần khi
#    ACTION ghi "device is absent after 1 s". Sau pwned/iBSS giữ nguyên cáp.

# 3. Boot lại từ DFU (không đụng NAND)
./pipeline/run.sh --from 10-dfu

# Nếu đã wipe và đang ở DFU lần hai:
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu

# Nếu installer đã xong nhưng trạng thái USB chưa rõ:
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed
```

`80-boot-installed` sẽ in **“đưa iPad về DFU rồi tiếp tục”** nếu không thấy
`1014`/`1227`; nó không tự đoán và không tự chạy lại installer.

`05ac:1281` (Recovery) là trạng thái **trung gian bình thường** giữa iBSS/iBEC
và m1n1; pipeline chỉ in một dòng thông báo và tiếp tục chờ `1014`. Không dừng
chain vì 1281. Nếu 1281 đứng yên quá lâu, đó là lúc iPad kẹt Recovery: power off
10–15 s rồi vào DFU từ trạng thái tắt hẳn.

Nếu USB trả `05ac:12ab`/`12a8` (iPad đã boot iOS): **không phải 1014**. Dừng
chain, power off iPad, và nếu host đã trải qua nhiều lần USB reset thì reboot
host để reset xHCI. Sau đó vào DFU từ trạng thái tắt hẳn. Stage 20 sẽ fail fast
thay vì chờ đủ thời gian.

## Debug độc lập (chỉ đọc)

Mọi script trong `debug/`:
- không lấy `state/pipeline.lock`, không ghi state/log;
- đọc sysfs, không hardcode `1-1`;
- kiểm tra rule 70/71 ở **cả** `/run/udev` và `/etc/udev`.

| Script | Trả lời câu hỏi |
|---|---|
| `debug/preflight.sh` | Stage map + preflight boot chỉ đọc |
| `debug/state.sh` | Checkpoint, gate, host change, history |
| `debug/install.sh` | Tổng hợp install: gate, secrets, lock, rollback, lệnh kế tiếp |
| `debug/host.sh` | Kernel, autoprobe, MFI, NBD, process lạ |
| `debug/udev.sh` | Rule 70/71 ở hai thư mục, quyền node USB |
| `debug/usb.sh` | Mọi thiết bị `05ac:*` và mode |
| `debug/dfu.sh` | Có đúng một `1227` không, node ghi được không |
| `debug/gadget.sh` | `1014` đã cấu hình chưa, `cdc_ncm`, IP host |
| `debug/net.sh` | Interface/route/ping, không tự thêm IP |
| `debug/guest.sh` | SSH, root, block, systemd của guest |
| `debug/processes.sh` | Lock, engine của pipeline, Orchard/installer lạ |
| `debug/image.sh` | Ảnh, kích thước, SHA mong đợi (`--hash` để băm thật) |
| `debug/logs.sh` | Log pipeline/stage/installer mới nhất |
| `debug/rollback.sh` | IPSW, `idevicerestore`, mức sẵn sàng rollback |

`debug/all.sh` chạy toàn bộ và trả về số check lỗi. Khi fail: chạy
`debug/state.sh`, `debug/logs.sh`, rồi script debug của stage tương ứng;
ghi lại **một biến đã đổi** trước khi retry.

`debug/install.sh` là bản tổng hợp **bổ sung** cho chuỗi 40–90: đọc
checkpoint, kiểm tra thứ tự gate, secrets, installer lock và rollback, rồi in
đúng lệnh kế tiếp. Nó không thay thế script chuyên biệt của từng stage.

## Ghi chú thiết kế

- `pipeline/stages.tsv` là manifest 5 cột duy nhất: workflow, stage, script,
  responsibility, debug. `run.sh --list` đọc trực tiếp file này.
- Không có subchain install riêng và không còn thư mục `scripts/install/`.
  Mọi stage install chạy trực tiếp từ `run.sh`.
- `state/pipeline-host.env` chỉ ghi các thay đổi host có thể phục hồi
  (autoprobe, MFI block, rule 70, usbmuxd). `--cleanup` không bật lại usbmuxd
  và không xoá rule 70.
- Rollback iPadOS là thao tác riêng, có uỷ quyền riêng:
  [ROLLBACK-IPADOS.md](../docs/ROLLBACK-IPADOS.md).
