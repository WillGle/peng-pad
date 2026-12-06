# Cài Linux vào internal storage — đường an toàn (đã audit)

Cập nhật: 2026-12-06 17:08 +07.

Mục tiêu: xoá iPadOS và cài **Omarchy A 0.4.8** (Arch-based) vào bộ nhớ trong
của iPad Air 1 (`j71`), với đường rollback iPadOS đã kiểm tra. Đây là path
**hai lần DFU** dùng các thành phần đã chạy thành công trên máy này.

> **Không dùng `scripts/install-full-reset.sh`.** Audit 2026-12-05 cho thấy
> script đó chưa từng qua bước 1: log `logs/ibss-auto-install.log` fail
> `gaster: tool exited with exit status: 127` trước khi xoá gì; RAM payload
> `hardware-check` không có `sfdisk`/`blockdev`. Script đã được thêm guard
> `ALLOW_UNVERIFIED_FULL_RESET=1`.

## Trạng thái hiện tại — 2026-12-06 17:08 +07

**Wipe và DFU đã xong; sáu lần install đầu fail ở PATCH, chưa ghi xong hệ.**

- `40-wipe`: `WIPE_OK=1`; `/dev/asp0n1` không còn partition.
- `50-poweroff` + `60-dfu`: `POWEROFF_OK=1`, `DFU2_OK=1`.
- `70-install` sáu lần: 16:13/16:17 TUI che prompt; 16:25 countdown không
  tạo được replug; 16:32 thiết bị tự trở lại DFU nhưng lệnh `[0s] unplug`
  cưỡng bức làm gaster restart RESET/SETUP và rơi về `05ac:1281`.
- **16:52 — lỗi prompt sau iBSS:** PATCH lúc 16:52:47; pwned DFU và iBSS lúc
  16:52:54. Watcher cũ vẫn còn cờ `patch_seen` dính và không có trạng thái
  pwned/iBSS, nên in `device is absent: UNPLUG ...` ở 16:52:54, 16:52:56 và
  16:52:58. Cáp bị rút trong lúc upload iBSS; installer fail lúc 16:52:59 với
  `recovery send: hardware fault or protocol violation`.
- **16:53 — installer tự retry:** `ibss-install-pty.sh` cũ gửi Enter/CR vào
  PTY mỗi 5 s. Sau fail, CR đó trả lời prompt recovery `Press Enter to start`,
  nên Orchard tự chạy lại và tới PATCH thứ hai lúc 16:53:57. Đã dừng run lúc
  16:54:39; checkpoint ghi `70-install failed/interrupted`.
- **17:03 — state machine mới chạy thật:** PATCH lúc 17:03:34; watcher in
  đúng **một** ACTION `device is absent after 1 s` lúc 17:03:36 và không lặp
  lại. Không có replug; Orchard reset port ba lần rồi bỏ cuộc lúc 17:05:22.
  Installer exit 8, stage 70 fail, **không tự retry**. Đây là bằng chứng cho
  hành vi một-prompt/không-auto-retry, không phải một lần cài thành công.
- **17:06 — orphan watcher giữ lock:** subshell `tail | while` bên trong
  watcher thừa hưởng fd 9 và sống sót sau khi stage exit, giữ
  `state/pipeline.lock` trong `anon_pipe_read`. Đã dừng orphan lúc 17:06:40.
  Watcher giờ đóng fd 9, dùng process substitution và bị `pipeline_kill_tree`
  diệt; stage 80 dùng cùng kiểu.
- **Hiện tại:** không còn USB Apple, không còn process, pipeline lock FREE;
  checkpoint `70-install` status `failed`, note `interrupted` (17:05:23).
  iPad **không** còn ở DFU; phải giữ Power 10–15 s cho tắt hẳn rồi vào DFU từ
  trạng thái tắt trước lần test tiếp theo.
- **Code đã sửa; mới test một phần trên phần cứng (17:03):**
  - `lib/patch.sh` là state machine dùng chung cho stage 70, boot engine và
    stage 80; chỉ nhắc replug trước pwned/iBSS, một lần mỗi PATCH, sau debounce
    1 s và kiểm tra sysfs 1227/1281; sau pwned/iBSS im lặng.
  - `ibss-install-pty.sh` không còn tự gửi Enter/CR; installer không tự retry.
  - `run_stage` chạy stage ở background với `<&0` + `wait`, nên INT/TERM diệt
    được cả cây process và ghi checkpoint `failed/interrupted`.
  - Watcher stage 70/80 đóng fd 9 và dùng process substitution; trap diệt
    watcher tree, nên orphan không thể giữ pipeline lock.
- Offline suite **144 passed, 0 failed**; `tests/run-all.sh --quick` PASS
  (`27 PASS, 2 WARN`), full chain PASS (`28 PASS, 1 WARN`) lúc 17:08. Số
  PASS/WARN thay đổi tùy có iPad DFU hay không.
- Installer chưa ghi xong hệ thống. Rollback: IPSW 12.5.8/16H88 +
  `idevicerestore`.
- **Chưa test phần cứng đầy đủ:** `70-install` → `90-verify` chưa hoàn tất;
  watcher một-prompt/không-auto-retry đã chạy thật ở 17:03, nhưng chưa có lần
  cài thành công. Việc dọn orphan watcher sau 17:06 mới chỉ qua test host.

## 0. Vì sao path này an toàn hơn

| Thành phần | Trạng thái |
|---|---|
| Boot host-backed Arch v3 | Đã boot thật 18:56–19:14 và lại 2026-12-06 13:11–13:13; SSH/root pass |
| Wipe `asp0n1` | Chạy trong guest Linux đã boot, có `sfdisk`/`wipefs`/`blockdev` |
| Install Omarchy A | `ibss-install-pty.sh` đã cài thành công 2026-12-04 06:58 |
| Orchard wrapper | `scripts/orchard-stable.sh` (patched `/run` rule + libusb) |
| Release | Omarchy A 0.4.8, `apple-4k` boards có `j71` |
| Rollback | iPadOS 12.5.8/16H88 còn signed; IPSW SHA-256 khớp; `idevicerestore` proven |

Đánh đổi: cần **hai lần DFU** (một lần boot guest để wipe, một lần cài) thay vì
một lần. Đổi lại, không dùng RAM payload chưa được kiểm chứng.

## 1. Preflight (tự động trong chain)

`40-wipe` và `70-install` tự chạy `scripts/preflight-install.sh` trước hành
động phá huỷ; không cần chạy tay:

- `40-wipe`: thêm `--allow-orchard-disk` vì guest đang dùng Orchard disk
  server;
- `70-install`: chạy lại trước `ERASE`/installer.

Nếu preflight FAIL, stage dừng và không ghi gì. Có thể chạy tay để xem trước:

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./scripts/preflight-install.sh --allow-no-device
```

Các mục được kiểm tra:

- `orchard-stable.sh` + USB access ready;
- Omarchy A index → release.toml → SHA-256 → board `j71`;
- root/platform layer đã cache đúng size;
- `secrets/password.txt` >= 8 ký tự, `secrets/pin.txt` đúng 6 số;
- IPSW tồn tại, đúng size/SHA-256; Apple còn ký 12.5.8/16H88;
- `idevicerestore` resolve được qua `nix-shell`;
- `drivers_autoprobe=1`; không có installer/Orchard lạ đang chạy.

Nếu có `FAIL`, dừng lại. `WARN` là thông tin (ví dụ chưa cắm iPad).

## 2. Chuẩn bị vật lý

- Pin iPad **> 40%**; số 95% trong ghi chú cũ là của 2026-12-05, phải kiểm
  tra lại ngay trước khi wipe. Cắm cáp USB dữ liệu trực tiếp, không hub.
- Giữ laptop cắm sạc.
- Không chạy script nào khác trên iPad trong lúc làm.
- Đóng mọi Orchard/disk server cũ:
  ```sh
  pgrep -af '[o]rchard.*(launch|install)' || echo clean
  ```

## 3. Chạy pipeline: boot host-backed rồi wipe

Pipeline giữ một lock và một checkpoint. Không chạy `scripts/boot-ipad.sh` tay.

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb

# Boot host-backed Arch v3. Stage 00..30 tự cài rule 70, chờ DFU,
# chạy engine một lần, cấu hình NCM và đặt BOOT_OK.
./pipeline/run.sh --new-run --mode disk --profile baseline

# Khi BOOT_OK=1: wipe chỉ /dev/asp0n1, poweroff, rồi DFU lần hai.
ALLOW_INTERNAL=1 ./pipeline/run.sh install --until 60-dfu
```

`40-wipe`:
- xác nhận guest root là `/dev/nbd*` trước khi làm gì;
- chạy dry-run, chỉ tiếp tục khi thấy `DRY RUN OK`;
- hỏi gõ `ERASE` (không có `--yes` nào bỏ qua bước này);
- wipe chỉ `/dev/asp0n1`, kiểm tra không còn partition, đặt `WIPE_OK`.

`50-poweroff` poweroff guest, dừng engine, xác nhận `05ac:1014` biến mất.
`60-dfu` chờ DFU lần hai và đặt `DFU2_OK`.

### Debug sau từng stage (chỉ đọc)

Chạy `./debug/install.sh` bất cứ lúc nào để xem gate nào đã xong, thiếu gì và
lệnh kế tiếp. Nó không lấy lock và không ghi state/log. Ngoài ra:

| Sau stage | Lệnh | Kỳ vọng |
|---|---|---|
| `40-wipe` | `./debug/state.sh`; `./debug/guest.sh` | `WIPE_OK=1`; guest vẫn sống; root vẫn `/dev/nbd*` |
| `50-poweroff` | `./debug/processes.sh`; `./debug/gadget.sh` | không còn engine/Orchard; không còn `05ac:1014` |
| `60-dfu` | `./debug/dfu.sh`; `./debug/udev.sh` | đúng một `05ac:1227`; node ghi được; rule 70 đúng |
| `70-install` | `./debug/processes.sh`; `./debug/logs.sh` | chỉ một installer; log PTY có tiến triển; `INSTALL_OK` |
| `80-boot-installed` | `./debug/processes.sh`; `./debug/gadget.sh`; `./debug/net.sh`; `./debug/guest.sh` | một launcher; `1014` config=1; NCM lên; root `/dev/asp0n1p2` |
| `90-verify` | `./debug/guest.sh`; `./debug/state.sh` | root `/dev/asp0n1p2`, `ID=omarchy`, 0 failed unit, `VERIFY_OK=1` |

Tại `70-install` và `80-boot-installed`, terminal chỉ hiện **PATCH** và
ACTION theo trạng thái USB thực tế:

- `device self-recovered` hoặc `device is back in DFU` → **không rút**;
- `device is absent after 1 s` → rút/cắm **một lần**;
- `pwned DFU reached` / `iBSS/m1n1 upload started` → giữ cáp; USB drop trong
  iBSS là bình thường;
- recovery prompt hoặc stage báo fail → **Ctrl-C, không nhấn Enter**, giữ log,
  power off và vào DFU nguội. Không retry tại chỗ.

Không còn countdown `[0s]/[1s]/[6s]/[7s]`. Nếu không thấy ACTION mới, không
rút cáp.

## 4. Stage 2 — cài Omarchy A từ DFU

```sh
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 70-install
```

`70-install` kiểm tra secrets, Orchard USB access và installer lock, hỏi gõ
`ERASE`, rồi chạy `scripts/ibss-install-pty.sh` **một lần** với
`ASSUME_YES=1` (prompt ERASE của installer đã được stage xác nhận). Không
retry tự động. PTY không còn được tự động gửi Enter; nếu Orchard hiện prompt
recovery, dừng bằng Ctrl-C thay vì trả lời prompt.

Installer sẽ:
1. Kiểm tra release, secrets, Orchard USB access.
2. In lại tổ hợp DFU và chờ `05ac:1227`.
3. Dùng `orchard-stable.sh install ... --no-split --yes --ssh --busy-cpu --ibss`.
4. Cài Omarchy A 0.4.8 lên toàn đĩa; log:
   - `logs/ibss-install-pty.log`
   - `logs/install-pty-<timestamp>.log`
   - `/tmp/opencode/install-pty.log` (PTY)

Không rút cáp. Thời gian dự kiến 10–20 phút sau DFU.

`80-boot-installed` không giả định trạng thái sau install. Nếu không thấy
`1014` hoặc `1227`, nó in **“đưa iPad về DFU rồi tiếp tục”** và chờ. Khi DFU
sẵn sàng, nó áp lại USB profile, chạy `scripts/orchard-stable.sh launch
--ibss` trực tiếp (không qua `boot-ipad.sh`), dùng state machine PATCH chung,
chờ SSH và đặt `INSTALLED_BOOT_OK`. Phần profile + watcher này **chưa có log
phần cứng**; lần install đầu phải theo dõi terminal.

## 5. Xác minh sau cài

```sh
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 90-verify
```

`90-verify` yêu cầu root `/dev/asp0n1p2`, `ID=omarchy`, không failed unit,
rồi đặt `VERIFY_OK`. Có thể xem trực tiếp:

```sh
./debug/guest.sh
```

Kỳ vọng: Omarchy A trên `/dev/asp0n1p2`; SSH qua USB NCM hoạt động; không có
failed unit. Nếu SSH chưa lên, đọc serial/`orchard devices` trước khi thay đổi.

## 6. Nếu fail — rollback iPadOS

Điều kiện: Apple còn ký 12.5.8/16H88; iPad ở DFU hoặc Recovery; Linux/Orchard
đã dừng.

```sh
./scripts/idevicerestore-reset.sh
# gõ ERASE khi được hỏi
```

- Xoá toàn bộ NAND rồi restore iPadOS 12.5.8.
- Log: `logs/idevicerestore-<timestamp>.log`.
- Kỳ vọng: `Status: Restore Finished` + `DONE`; iPad lên Hello/setup.
- Nếu Apple đã ngừng ký: restore thường sẽ fail; xem
  `docs/ROLLBACK-IPADOS.md`.

## 7. Những gì không làm

- Không chạy `scripts/install-full-reset.sh` (unverified; xem đầu trang).
- Không chạy `scripts/ibss-install-only.sh` (deprecated; thiếu PTY, hardcode 1-1).
- Không dùng `--split`/`--no-split` ngoài các lệnh trên.
- Không format `asp0n2`…`asp0n10`; chỉ `asp0n1`.
- Không rút cáp trong Stage 2.
- Không xoá IPSW/`firmware/` cho đến khi hệ mới boot ổn định.

## 8. Liên kết

- [Rollback iPadOS](ROLLBACK-IPADOS.md)
- [Boot chain](BOOT-CHAIN.md)
- [Device profile](DEVICE.md)
- [Agent handoff](AGENT-PROMPT-IPAD-BOOT.md)
- [Benchmarks](BENCHMARKS-20261205.md)
- `scripts/preflight-install.sh`
- `scripts/wipe-asp0n1.sh`
- `scripts/ibss-install-pty.sh`
