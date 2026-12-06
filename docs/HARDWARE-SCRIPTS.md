# Hardware scripts — inventory + port plan

Nguồn: iPad Air 1 (`j71`), Omarchy A. Đã copy về `ipad-config/hardware/` để
port sang Alpine/OpenRC. Đây là phần còn thiếu trước khi coi release là
hardware-ready.

## 1. Đã copy

| File | Loại | Phụ thuộc chính | Trạng thái Alpine |
|---|---|---|---|
| `arch-ipad-scale-output` | bash | `wlr-randr`, `omarchy-panel-scale` | thay bằng scale 2 inline trong autostart |
| `arch-ipad-touch-output` | bash | sysfs input + labwc `<touch>` | dùng được; nên map theo output từ `wlr-randr` |
| `arch-ipad-rotate-output` | Python | `wlr-randr`, `iio-sensor-proxy`/`monitor-sensor` | dùng được (rootfs có iio-sensor-proxy) |
| `arch-ipad-auto-brightness` | Python | IIO lux, backlight, `busctl`/`monitor-sensor` | dùng được với fallback IIO; chưa bật |
| `omarchy-brightness-display-apple` | bash | `brightnessctl`/sysfs | dùng được |
| `omarchy-keyboard` | Python | labwc IPC, `wtype`/`wvkbd` | dùng được; hiện có KBD toggle |
| `omarchy-powerd` | Python | systemd-logind, qs IPC, evdev | **phải viết lại** cho seatd/không qs |
| `omarchy-mute-switch` | Python | evdev/gpio, PipeWire | cần port/daemon nhỏ |
| `omarchy-powerctl`, `omarchy-radio-policy` | Python | logind/NetworkManager | cần port |
| `arch-ipad-login-session` | bash | greetd/logind/systemd user bus | thay bằng `.bash_profile` + `dbus-run-session` |

## 2. Phần đã có trong Alpine rootfs

- `iio-sensor-proxy`, `pipewire`, `wireplumber`, `pipewire-alsa`,
  `brightnessctl`, `swaylock`, `swayidle`, `python3`, `wtype`.
- Kernel modules trong platform layer: `apple-oscar` (accelerometer),
  `tsl2583` (ALS), `apple-z2`/touch, `brcmfmac`, `btbcm`/`hci_uart`,
  `snd-soc-cs42l81`, `snd-soc-apple-s8000-mca`.
- **Firmware** (từ iPad, thêm vào base v6):
  `brcm/brcmfmac43241-j71-usb*.bin`, `brcm/BCM.apple,j71*.hcd`,
  `apple/j72-fwstart.z2fw`, `apple/s5l8960x-oscar.bin`, GPU binaries.
- Platform layer chỉ có `regulatory.db`/`.p7s`; các firmware thiết bị nằm
  trong rootfs v6 để tránh trùng file với layer.

## 3. Wi-Fi / Bluetooth

- Dùng NetworkManager + BlueZ (đã ở default runlevel) + firmware v6.
- `omarchy-wifi-country.service` (systemd) thay bằng dispatcher/`iw reg set`
  trong NetworkManager hoặc script OpenRC.
- USB network `orchard-usb` + `udhcpd` đã có trong layer.
- Chưa test trên hardware; cần boot bản cài hoặc VT2 với firmware/modules.

## 4. Audio

- PipeWire/WirePlumber start trong `labwc-autostart` (session bus của
  `dbus-run-session`), `pipewire-alsa` đã thêm.
- UCM `alsa-ucm-conf` có trong base; codec modules ở platform layer.
- Cần test `wpctl status`, `speaker-test` trên iPad sau khi cài.

## 5. PIN lock

- `swaylock` + PAM `/etc/pam.d/swaylock` có trong base.
- Hai lựa chọn:
  1. Đặt password account mới = PIN 6 số (SSH chỉ dùng key dropbear
     `-s -g`), `swaylock` dùng PIN. Đơn giản, khớp UX iPad.
  2. Giữ password dài + viết PAM/locker riêng cho PIN. Nhiều việc hơn.
- Đề xuất Level 1: chọn (1), thêm `swaylock -f` vào keybind `W-l` + nút LOCK
  trên bar; test trên VT2 trước.

## 6. Thứ tự port

1. `touch-output` + `rotate-output` vào autostart distro; test trên VT2
   (không bật trong harness VT2 hiện tại để tránh mất touch).
2. `brightness` buttons + `swaylock`/`W-l` + idle lock.
3. PipeWire/WirePlumber test.
4. Wi-Fi/BT firmware/module test trên bản cài.
5. Viết lại `powerd`/`mute-switch` cho seatd + evdev; bỏ qs/logind.
6. PIN lock (password = PIN) + test khóa/mở.

## 7. Trạng thái sau v7 (19:07)

- **Đã port**: touch-output, rotate-output, brightness (`brightnessctl` +
  udev rule `70-ipad-backlight.rules`), audio startup (PipeWire/WirePlumber),
  `swaylock` + `W-l`/nút LOCK. Orchard yêu cầu account password ≥8 ký tự, nên
  PIN 6 số **không** dùng làm account password; dùng `secrets/password.txt`.
- **Đã kiểm tra trên iPad**:
  - touch-output → `iPad Air Touchscreen` map `Unknown-1` (đúng output).
  - sysfs backlight `root:video` 0660; tablet ghi được 2047 → 1944 → 2047.
  - PipeWire thấy `Built-in Audio` speakers + internal mic (muted).
  - `monitor-sensor --accel` bị `AccessDenied` vì VT1 Omarchy đang giữ claim;
    Alpine session sẽ là client duy nhất sau khi cài.
  - `swaylock 1.8.5`, PAM `/etc/pam.d/swaylock` dùng `base-auth`.
- **Chưa port**: powerd/mute-switch (logind/qs), Wi-Fi country dispatcher,
  auto-brightness enable, PIN keypad trên lock screen.
- **Blocker touch PIN**: swaylock che wvkbd; cần custom locker vẽ keypad.
