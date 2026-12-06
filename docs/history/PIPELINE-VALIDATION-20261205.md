# Pipeline validation — baseline 2026-12-05 20:56

> **Đã superseded:** xem [PIPELINE-IMPLEMENTATION-NOTES-20261205.md](PIPELINE-IMPLEMENTATION-NOTES-20261205.md) cho trạng thái sau triển khai. Báo cáo dưới đây là baseline lịch sử.

Người validate: phiên **validator** (chỉ đọc, không sửa code)
Phạm vi: snapshot `pipeline/`, `lib/`, `debug/` tại **20:56 +07**.
Môi trường: iPad **tắt**, không USB `05ac:`, không Orchard/installer chạy.
**Không chạy stage phần cứng, không wipe, không cài.**

> Đây là baseline giữa lúc phiên triển khai đang sửa. Kết quả cuối sẽ được
> chạy lại khi có `docs/PIPELINE-IMPLEMENTATION-NOTES-20261205.md`.
> Brief hợp đồng: [PIPELINE-OPTION-A-BRIEF.md](PIPELINE-OPTION-A-BRIEF.md).

## PASS

| Test | Kết quả |
|---|---|
| `bash -n` toàn bộ `pipeline/*.sh`, `pipeline/stages/*.sh`, `lib/*.sh`, `debug/*.sh` | **21/21 OK** |
| `./pipeline/run.sh --list` khi `state/pipeline.lock` đang bị giữ bởi process khác | **OK**, báo `lock: HELD`, không treo, không lấy lock |
| `--from khong-ton-tai` | **rc=2**, báo `unknown or ambiguous stage`, liệt kê stage |
| `--until khong-ton-tai` | **rc=2**, cùng thông báo |
| `run_stage` với lệnh `false` (bản copy tạm, có `pipefail`) | **rc=1**, checkpoint `STATUS=failed`, log được giữ |
| Resume checkpoint `STATUS=failed INDEX=2` | Chạy lại đúng `20-boot`, không quay về 00 |
| Stage fail trong `run.sh` (stub `exit 7`) | **rc=7**, dừng chain, checkpoint `STATUS=failed` |

Các điểm này đã sửa đúng so với bản cũ: failure propagation, resume sau fail,
validate `--from`/`--until`, `--list` không lấy lock.

## FAIL — P0

### State injection vẫn còn

`pipeline/lib.sh` → `checkpoint_load()` vẫn `. "$STATE_FILE"` (source) chưa
quote. Test trên bản copy tạm với:

```text
NOTE=x; touch /tmp/opencode/PWNED_BY_STATE
```

Kết quả: **file `/tmp/opencode/PWNED_BY_STATE` đã được tạo** →
state chứa ký tự đặc biệt vẫn thực thi lệnh. Cần ghi state bằng
`printf '%s=%q\n'` hoặc parse bằng `sed`/`grep` như `debug/lib.sh` đang làm.
Đây là lỗi duy nhất trong baseline có thể dẫn tới thực thi lệnh ngoài ý muốn.

## FAIL / thiếu — P1

| Vấn đề | Bằng chứng |
|---|---|
| `pipeline/run.sh install` trỏ tới `pipeline/install/run.sh` **chưa có** | `ls` → MISSING; chạy `./pipeline/run.sh install` sẽ fail ngay |
| `debug/doctor.sh` được `pipeline/lib.sh` và `pipeline/run.sh` nhắc tới nhưng **chưa có** | `ls` → MISSING |
| `debug/state.sh` có nhưng mode `644`, không chạy được | `./debug/state.sh` → `Permission denied` |
| Các entry point debug mới có thể còn `644` | `debug/rollback.sh`, `debug/image.sh`, `debug/net.sh` đang `644`; nếu là script độc lập cần `+x` |
| `PIPELINE_STAGES` mới có 4 stage | Chưa có `40-wipe` … `90-verify`; chưa đạt stage map phương án A |
| Chain cũ vẫn tồn tại | `scripts/install/run.sh` còn; `scripts/install/10-boot-host.sh` vẫn gọi thẳng `scripts/boot-ipad.sh` → entry point thứ hai |
| `debug/lib.sh` dùng `INSTALL_STAGES` tên cũ | `preflight boot-host guest-check wipe-ipados poweroff-guest install-omarchy boot-installed verify`; cần khớp stage map mới hoặc bỏ |

## Chưa test (cần phần cứng / cần chain hoàn chỉnh)

- Chạy thật `00-preflight` → `30-guest-verify` trên iPad.
- `40-wipe`, `50-poweroff`, `60-dfu`, `70-install`, `80-boot-installed`,
  `90-verify`.
- Hành vi sau `orchard install --ibss`: iPad ở DFU hay tự boot (stage 80).
- Gating `ALLOW_INTERNAL=1` + `ERASE`: phải kiểm tra `PIPELINE_ASSUME_YES`
  **không** bỏ qua xác nhận phá huỷ.
- `debug/*` không ghi state/log — mới kiểm tra bằng grep, chưa chạy hết.

## Việc phiên triển khai cần làm trước lần validate cuối

1. Sửa state injection (`checkpoint_load`).
2. Hoàn tất `pipeline/install/run.sh` hoặc bỏ nhánh `install` khỏi `run.sh`.
3. Thêm `debug/doctor.sh` hoặc bỏ tham chiếu; `chmod +x` các debug entry point.
4. Mở rộng `PIPELINE_STAGES`/install stages đúng phương án A.
5. Deprecate `scripts/install/run.sh`; không để nó gọi `boot-ipad.sh` trực tiếp.
6. Ghi `docs/PIPELINE-IMPLEMENTATION-NOTES-20261205.md` (mục 6 của brief).

Sau đó validator chạy lại toàn bộ mục 5 trong brief và cập nhật file này
thành PASS/FAIL cuối. **Không chạy thử trên iPad cho đến khi có uỷ quyền.**
