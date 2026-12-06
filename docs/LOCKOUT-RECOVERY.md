# Mở khoá iPad Air 1 (Orchard/Omarchy A)

## 1. Thông tin đúng

| Thứ | Giá trị | Dùng cho |
|---|---|---|
| PIN màn hình khoá | **474601** (6 số) | Lock screen, keypad tự submit sau 6 số |
| Password tài khoản | `secrets/password.txt` (44 ký tự) | `sudo`, SSH — **không** mở lock |

- Installer đã dùng `--pin-file`; PIN nằm trong `/etc/orchard/pin`.
- Sai 5 lần → `pam_faillock` khoá **5 phút**. Đợi hết rồi thử lại **một lần**.
- Trên iPad, chạm không đánh thức panel đang tắt; **Home** hoặc **Power** mới
  đánh thức (touch mode).

## 2. Nếu thấy keypad số

1. Chạm 6 số **474601**.
2. Keypad tự gửi khi đủ 6 số; không cần Enter.
3. Nếu báo sai: đợi 5 phút, thử lại một lần. Đừng bấm liên tục.

## 3. Nếu thấy ô password (không có keypad)

Đây là qs được restart thủ công mà thiếu `OMARCHY_TOUCH_MODE=1`; lock dùng ô
password, còn bàn phím ảo nằm dưới lớp khoá nên không gõ được.

1. Cắm **cáp USB data** vào laptop (không qua hub; rút sạc tường nếu cần).
2. Home/Power để đánh thức.
3. Từ host:
   ```sh
   cd /mnt/vault/dev/hardware-lab/ipad-jb
   scripts/ipad-session.sh status
   scripts/ipad-session.sh restart-labwc
   ```
   `restart-labwc` chỉ kill compositor; wrapper
   `/usr/libexec/arch-ipad-login-session` tự chạy lại với
   `OMARCHY_TOUCH_MODE=1`. Không đụng greetd, không mất user manager/SSH.
4. Kiểm tra ảnh `logs/post-labwc-restart-*.png` và `ps -C qs,labwc`.
5. Nếu desktop hiện ra: mở khoá bình thường (nếu có lock), rồi chạy timing test.

## 4. Nếu màn hình đen

- Backlight vẫn bật, `grim` ra ảnh đen, `LockedHint=no`: nhiều khả năng
  ext-session-lock mồ côi sau khi qs bị kill lúc đang khoá (F22).
- Làm mục 3 (`restart-labwc`). Nếu vẫn đen, xem `journalctl -t omarchy-session`
  và `docs/FAILURES.md` F17/F22.

## 5. Không làm

- Không kill/restart `qs` khi màn hình đang khoá.
- Không kill `greetd`, không `loginctl terminate-session` kiểu thô.
- Không DFU/flash khi chưa cần; không lặp DFU khi pin yếu.
- Không nhập password 44 ký tự vào lock screen.

## 6. Sau khi mở khoá

```sh
scripts/ipad-session.sh status
scripts/ipad-session.sh restart-qs --timing   # chỉ khi lock=false
# user vuốt/tap; sau đó:
scripts/ipad-pull-timing.sh
```
