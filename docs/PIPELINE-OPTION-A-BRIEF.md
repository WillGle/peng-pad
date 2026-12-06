# Pipeline Option A — bản giao cho phiên đang triển khai

Từ: phiên **validator** (chỉ đọc, không sửa code pipeline)
Thời điểm: 2026-12-05 20:55 +07
Trạng thái phần cứng: iPad **đang tắt**, không có USB `05ac:`, không có
Orchard/installer chạy, **không có wipe/cài nào đã thực hiện**.

> Mục đích của file này: chốt **hợp đồng hành vi** của phương án A và các
> tiêu chí validate. Phiên triển khai sở hữu `pipeline/**`, `debug/**`,
> `lib/**`, `scripts/install/**`. Phiên validator **không sửa** các file đó;
> chỉ đọc, chạy test không phần cứng, rồi ghi báo cáo validate.

## 0. Trạng thái triển khai — 2026-12-06

Hợp đồng gốc bên dưới đã được triển khai đúng. Bản 7-stage/`scripts/install/`
trước đó đã bị thay thế:

1. **Đúng 10 stage**, một manifest 5 cột `pipeline/stages.tsv`:
   boot `00-preflight`, `10-dfu`, `20-boot`, `30-guest-verify`;
   install `40-wipe`, `50-poweroff`, `60-dfu`, `70-install`,
   `80-boot-installed`, `90-verify`.
2. **Một entry point:** `pipeline/run.sh`; install là
   `pipeline/run.sh install`. Không có `pipeline/install/` và
   `scripts/install/` đã bị xoá. Stage script từ chối chạy trực tiếp nếu
   không có `PIPELINE_LOCK_HELD=1`.
3. **Một lock** `state/pipeline.lock`, **một checkpoint**
   `state/pipeline-state.env` cho cả hai workflow. Gate: `BOOT_OK`, `WIPE_OK`,
   `POWEROFF_OK`, `DFU2_OK`, `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`.
4. **Bốn stage boot** dùng engine nội bộ. Chỉ `20-boot` gọi
   `scripts/boot-ipad.sh` (wrapper guard, detached, đúng một lần). Stage 80
   chạy `scripts/orchard-stable.sh launch --ibss` trực tiếp, áp lại USB
   profile và in PATCH/replug; khi trạng thái chưa xác định nó in
   “đưa iPad về DFU rồi tiếp tục”. Stage 80 vẫn chưa có log phần cứng sau
   install.
5. **Không auto-retry.** `PIPELINE_ASSUME_YES`/`--yes` không bỏ `ERASE`.
   Wipe/install cần `ALLOW_INTERNAL=1` và chỉ chạm `/dev/asp0n1`. PTY không
   được tự gửi Enter vào prompt recovery của Orchard.
6. **Debug chỉ đọc**, không lấy lock, kiểm tra rule 70/71 ở cả `/run/udev` và
   `/etc/udev`, dùng sysfs thay vì hardcode `1-1`.
7. **Ảnh mặc định duy nhất** là `out/ipad-work-arch-disk-v3.img` đã verify;
   không fallback low-memory.
8. **Trạng thái validate 2026-12-06 17:08 +07:** boot `00–30` đã chạy
   thành công **ba lần** trên iPad; lần mới nhất 15:28 (run
   `20261206-152540`) SSH lên sau 72 s, `1281` chỉ là transient, `BOOT_OK=1`,
   root `/dev/nbd0p2`, 0 failed unit. Stage 30 in system/user failed units có
   nhãn và summary trước `BOOT_OK`.
   Offline suite **144 passed, 0 failed**; `tests/run-all.sh --quick` PASS
   (`27 PASS, 2 WARN`), full chain PASS (`28 PASS, 1 WARN`) lúc 17:08.
   Rollback IPSW/`idevicerestore` sẵn sàng.
   `40-wipe`, `50-poweroff`, `60-dfu` đã pass phần cứng (`WIPE_OK`,
   `POWEROFF_OK`, `DFU2_OK`). `70-install` fail ở PATCH **sáu lần**; lần 16:32
   countdown `[0s] unplug` làm gaster mất thiết bị. Lần 16:52 watcher cũ vẫn
   nhắc replug sau pwned/iBSS, cáp bị rút trong iBSS và installer fail; sau đó
   PTY feeder tự gửi Enter, khiến Orchard tự retry lần hai. Đã dừng run.
   Lần 17:03 state machine mới in đúng một ACTION replug, không lặp, và
   installer exit 8 không tự retry khi không có replug. Sau đó phát hiện
   orphan watcher giữ lock; đã sửa bằng đóng fd 9 + process substitution +
   `pipeline_kill_tree`. Code hiện tại dùng `lib/patch.sh`: không nhắc sau
   pwned/iBSS, một prompt mỗi PATCH, debounce 1 s + kiểm tra sysfs; PTY không
   tự gửi Enter; `run_stage` background + `wait` để INT/TERM diệt cây process.
   **Chưa có lần cài thành công nào với các thay đổi này.** `70-install` → `90-verify` **chưa hoàn tất**;
   `./debug/install.sh` là bản tổng hợp chỉ đọc cho chuỗi install.
9. **Log convention:** `ACTION` cho hành động operator, `INFO` cho ngữ
   cảnh; stage 50 chờ power-off tới 300 s và in tiến độ mỗi 15 s. Stage 30 in
   system/user failed units có nhãn và summary trước `BOOT_OK`.

Kết quả test offline và các phần chưa verify trên iPad nằm trong
`docs/PIPELINE-IMPLEMENTATION-NOTES-20261205.md`.

## 1. Hợp đồng bắt buộc (phương án A)

1. **Một entry point cho operator:** chỉ `pipeline/run.sh`.
   - Boot: `pipeline/run.sh [--from ...] [--until ...]`.
   - Internal install: `pipeline/run.sh install ...` (hoặc tên tương đương đã
     ghi trong README), nhưng operator **không** gọi trực tiếp
     `pipeline/install/run.sh` hay `scripts/install/run.sh`.
2. **Một lock:** boot và install không được chạy đồng thời. Mọi entry point
   nội bộ (kể cả `pipeline/install/run.sh` nếu tồn tại) phải lấy cùng
   `state/pipeline.lock`, hoặc bị `run.sh` gọi với một biến chứng minh
   parent đã giữ lock.
3. **Một state/checkpoint có thể đọc được:** `state/pipeline-state.env` là
   nguồn sự thật cho workflow đang chạy. Nếu install dùng file riêng, phải
   ghi rõ trong README và `run.sh --list`/`status` phải hiển thị cả hai
   workflow; không được có hai checkpoint mâu thuẫn cùng lúc.
4. **Không trùng logic boot:** install chain phải tái sử dụng boot stages
   (00–30) hoặc yêu cầu checkpoint boot đã OK. Không được có stage thứ hai
   gọi thẳng `scripts/boot-ipad.sh`.
5. **Mỗi stage một trách nhiệm:** không stage nào vừa boot vừa wipe vừa cài.
6. **Không auto-retry.** Stage fail dừng chain; log và checkpoint được giữ.
7. **Gating phá huỷ:** `PIPELINE_ASSUME_YES=1` chỉ được bỏ qua prompt
   “sẵn sàng vật lý”. Nó **tuyệt đối không** được bỏ qua xác nhận `ERASE`
   của wipe/install. Wipe/install cần thêm `ALLOW_INTERNAL=1` (hoặc tên
   tương đương) và chỉ tác động `/dev/asp0n1`.
8. **Không chạm iPad** trong lúc validate; mọi test phải chạy trên host,
   không phần cứng, hoặc trên bản copy tạm.
9. **Log ngữ nghĩa + visual:** mọi `.sh` dùng `lib/notify.sh`. Việc operator
   phải làm (giữ Power, cắm/rút cáp, gõ `ERASE`, chạy lệnh) phải là `ACTION`;
   `INFO` chỉ dành cho ngữ cảnh/trạng thái. Log có icon/rule và màu khi
   terminal (`ACTION ➜`, `OK ✓`, `FAIL ✗`), tắt bằng `NO_COLOR=1` hoặc
   `NOTIFY_COLOR=never`. Stage 70 tách TUI Orchard ra log riêng.
10. **Kiểm thử tự động trong một chain:** `tests/run-all.sh` chạy syntax,
    offline suite và install preflight. Trong chain vận hành, `40-wipe` và
    `70-install` tự chạy install preflight; operator chỉ còn DFU, PATCH replug
    và `ERASE`.

## 2. Stage map đã chốt

Boot:

| Stage | Trách nhiệm |
|---|---|
| `00-preflight` | Host + image + kit read-only; không DFU, không USB write |
| `10-dfu` | Chờ/xác nhận `05ac:1227`; người bấm nút |
| `20-boot` | Chạy `scripts/boot-ipad.sh` đúng một lần; `MODE=disk` mặc định cho install, `IMAGE` trỏ ảnh đã verify |
| `30-guest-verify` | Cấu hình NCM `172.16.42.2/30`, SSH, xác nhận root `/dev/nbd*` khi `MODE=disk`, chạy baseline |

Install (gated):

| Stage | Trách nhiệm |
|---|---|
| `40-wipe` | Dry-run rồi wipe **chỉ** `/dev/asp0n1`; cần `ALLOW_INTERNAL=1` + `ERASE` |
| `50-poweroff` | Poweroff guest sạch, dừng Orchard, xác nhận `05ac:1014` biến mất |
| `60-dfu` | DFU lần hai, xác nhận `05ac:1227` |
| `70-install` | Gọi installer đã proven; cần `ALLOW_INTERNAL=1` + `ERASE`; không retry |
| `80-boot-installed` | Boot hệ vừa cài (DFU/reference tùy trạng thái thực tế), chờ SSH |
| `90-verify` | Root `/dev/asp0n1p2`, `ID=omarchy`, systemd không failed unit |

Nếu phiên triển khai giữ `pipeline/install/` như một subchain, các stage
40–90 vẫn phải có tên tương ứng và xuất hiện trong `--list`/`install --list`.
Không được để `40-internal` trong comment mà không có script.

## 3. Việc đang dở tại thời điểm bàn giao (đã quan sát)

Tại 20:52–20:54, các file sau đang được sửa: `pipeline/lib.sh`,
`pipeline/run.sh`, `pipeline/stages/00..30`, `lib/notify.sh`,
`lib/image.sh`, `lib/guest.sh`, `lib/net.sh`, `lib/usb.sh`.

Các điểm **chưa hoàn chỉnh** cần xử lý:

- `PIPELINE_STAGES` trong `pipeline/lib.sh` vẫn chỉ có 4 stage; chưa có
  40–90.
- `pipeline/run.sh install` trỏ tới `pipeline/install/run.sh` **chưa tồn tại**.
- `pipeline/lib.sh` gọi `./debug/state.sh` và `./debug/doctor.sh` **chưa tồn tại**;
  `debug/` hiện vẫn là bộ cũ (`chain-state.sh`, `host.sh`, ...).
- `scripts/install/run.sh` (chain cũ) vẫn tồn tại và `10-boot-host.sh` vẫn
  gọi thẳng `scripts/boot-ipad.sh`. Nếu giữ, phải deprecate/không còn là
  entry point thứ hai.
- `checkpoint_load` trong `pipeline/lib.sh` vẫn `source` state file chưa
  quote (xem mục 4.1).
- `state/pipeline-state.env` chưa có; `state/pipeline.lock` đang tồn tại
  (0 byte, free).

## 4. Lỗi/tiêu chí phải xử lý

### 4.1 State injection (P0)

`pipeline/lib.sh` dòng ~47: `. "$STATE_FILE"` với các dòng
`NOTE=exit 1`, `SCRIPT=... /path` sẽ thực thi `1`, `disk`, `SSH`, ...
Validator đã tái hiện trên bản cũ: `disk: command not found`,
`SSH: command not found`. Yêu cầu:

- Ghi state bằng `printf '%s=%q\n'` (hoặc parse an toàn, không `source`).
- Test: state chứa `NOTE=exit 1; touch /tmp/pwned` → `checkpoint_load`
  không được tạo `/tmp/pwned`, không chạy lệnh lạ.

### 4.2 Failure propagation (P0)

- Stage 20 (và mọi stage) phải exit **nonzero** khi engine fail. Bản cũ
  dùng `if run_stage ...; then ... fi` ở lệnh cuối nên nuốt lỗi.
- Test: thay `scripts/boot-ipad.sh` bằng stub `exit 1` trong bản copy tạm;
  stage 20 phải trả nonzero và checkpoint `STATUS=failed`.
- Nếu `run_stage` dùng `"$@" | tee`, phải có `set -o pipefail` hoặc đọc
  `PIPESTATUS[0]`; nếu không, exit code của `tee` che mất lỗi.

### 4.3 Resume (P0)

- `STATUS=ok` → chạy stage kế tiếp.
- `STATUS=failed|running` → chạy lại **chính stage đó**, không quay về 00.
- `--from`/`--until` sai tên → exit 2, không âm thầm chạy từ 00.
- Checkpoint trỏ stage không còn tồn tại → báo rõ và yêu cầu `--from`,
  không tự đoán.
- Test trên bản copy tạm với state tổng hợp; không ghi vào state thật.

### 4.4 Lock và debug read-only

- `pipeline/run.sh --list` phải chạy được **khi một run khác đang giữ lock**
  (chỉ đọc trạng thái, không lấy lock).
- `debug/*` không được lấy lock, không ghi log/state; `--list` không được
  tạo file mới (hoặc phải chấp nhận và ghi rõ).
- Debug phải dùng `usb_apple_devices`/sysfs, không hardcode `1-1`;
  kiểm tra rule ở cả `/run/udev` và `/etc/udev`; không trỏ image
  `low-memory` nếu ảnh đã verify là `out/ipad-work-arch-disk-v3.img`.

### 4.5 Process detection

`00-preflight` phải phát hiện: `orchard`, `orchard-patched`,
`orchard-disklog`, `proot ... orchard`, `boot-ipad.sh`,
`ibss-install*`, `idevicerestore`. `pgrep -x orchard` là không đủ.

### 4.6 NCM / SSH

- `30-guest-verify` phải tự thêm `172.16.42.2/30` (hoặc in đúng lệnh sudo
  nếu `sudo -n` fail) trước khi kết luận SSH fail.
- Khi `MODE=reference`, không được đòi root `/dev/nbd*`.
- Khi `MODE=disk`, phải **từ chối wipe** nếu root không phải `/dev/nbd*`.

### 4.7 Ảnh đã verify

- Ảnh boot thật đã dùng: `/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`.
- `MODE=disk` phải yêu cầu `IMAGE` tường minh hoặc mặc định đúng ảnh này;
  không được âm thầm chọn `low-memory` / ảnh khác.
- README và `lib/image.sh` phải thống nhất.

### 4.8 Stage 80 chưa có bằng chứng

Chưa có log xác nhận sau `orchard install --ibss` thiết bị ở DFU hay tự
boot. Không được tuyên bố stage 80 “tự động” nếu chưa có log. Nếu chưa
verify, stage 80 phải in rõ: “đưa iPad về DFU rồi tiếp tục”, và không được
giả định trạng thái.

## 5. Bộ test validate (validator sẽ chạy)

Không cần phần cứng:

```sh
# 1. Cú pháp + file tham chiếu tồn tại
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh lib/*.sh debug/*.sh
for f in $(grep -rhoE '(\./)?(pipeline|debug|lib|scripts)/[A-Za-z0-9._/-]+\.sh' \
  pipeline lib debug | sort -u); do [ -e "$f" ] || echo "MISSING $f"; done

# 2. --list không lấy lock, chạy được khi lock bị giữ
flock state/pipeline.lock sleep 5 &
sleep 0.2
./pipeline/run.sh --list

# 3. --from/--until sai phải exit 2
./pipeline/run.sh --from khong-ton-tai; echo "rc=$?"
./pipeline/run.sh --until khong-ton-tai; echo "rc=$?"

# 4. State injection + resume + failure propagation: chạy trên bản copy
#    /tmp/opencode/validate-pipeline, thay stage bằng stub.
```

Tiêu chí PASS:

- `--list` hiển thị đủ stage, checkpoint, lock; không treo khi lock held.
- `--from`/`--until` sai → rc=2, thông báo rõ.
- State chứa ký tự đặc biệt không thực thi lệnh.
- Resume `failed` đúng stage; `ok` sang stage kế; unknown stage báo rõ.
- Stage 20 stub-fail → rc≠0, checkpoint failed.
- `PIPELINE_STAGES` khớp file stage và README.
- Không còn entry point thứ hai gọi thẳng `boot-ipad.sh`.
- `debug/*` không lấy lock/không ghi state.
- Không có test nào chạm iPad.

## 6. Bàn giao ngược

Khi phiên triển khai xong, ghi một trong hai:

- `docs/PIPELINE-IMPLEMENTATION-NOTES-20261205.md`, hoặc
- cập nhật trực tiếp file này ở mục “Trạng thái triển khai”.

Nội dung cần có:

1. Stage map cuối cùng + file tương ứng.
2. State/lock design (một file hay hai; workflow nào).
3. Đã test gì (no-hardware), kết quả.
4. Chỗ nào **chưa** verify trên iPad (đặc biệt stage 80).
5. `scripts/install/run.sh` đã deprecate/chưa.
6. Lệnh validate đề nghị.

Validator sẽ ghi `docs/PIPELINE-VALIDATION-20261205.md` với PASS/FAIL và
bằng chứng; **không sửa code**. Nếu có FAIL, validator chỉ mô tả lỗi +
file:line + cách tái hiện, để phiên triển khai sửa.

## 7. An toàn

- Không chạy `40-wipe`, `70-install`, hay bất kỳ lệnh nào ghi NAND khi
  chưa có uỷ quyền rõ ràng của người dùng.
- Không dùng `PIPELINE_ASSUME_YES` để bỏ qua `ERASE`.
- Không tự retry sau fail; giữ log.
- Không xoá IPSW/`firmware/`, không sửa `docs/ROLLBACK-IPADOS.md`.
- iPad hiện đang tắt; không bật/DFU trong lúc validate.
