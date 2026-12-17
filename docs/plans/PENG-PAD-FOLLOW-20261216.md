# PENG-PAD follow plan — 1 file (2026-12-16)

Mục tiêu: exploit checkm8 A7 và own `peng-pad` (iPad4,1 / j71). Probe + exploit bằng thin-client trước, own completely, sau đó mới import modules. Không cần máy khi đọc file này.

## 0. Inventory (đã scrape)

- Máy: iPad Air Wi-Fi A1474, A7 S5L8960X CPID 0x8960, 1GB RAM, 1536x2048, 32GB `/dev/asp0n1`, ECID `000005B42BBEFF90`. iPadOS gone. DFU `1227` duy nhất exploit được. `1281` Recovery thoáng qua. `1014` gadget Linux. `4141` Pongo (checkra1n only).
- Lần tốt: `20261206-152540` 20:21 `PWND -> iBSS/iBEC/m1n1 -> 1014 -> SSH -> BOOT_OK=1`. SETUP 0 bytes vẫn pass. Replug 2 `[6s]/[7s]` quyết định, PWND ~5.5s sau.
- Frozen route: `orchard-disklog 0.3.15 beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX` unset, không `ORCHARD_PORT_RESET_SECONDS`, không `PATCH_TIMING=auto`, port reset default 10s x3, udev trigger `05ac`, profile `baseline` (autoprobe=1, 1 rmmod, không MFI block).
- Host hiện tại: kernel `7.3.8` chưa kiểm (tốt `7.3.6`, xấu `7.3.7`), `doctor USB NOT ready` (mất `/run/udev/rules.d/70` sau reboot), checkpoint image sai path cũ (`.../hardware-lab/build/...` vs thật `./build/arch-distro/out/ipad-work-arch-disk-v3.img`), stale `ENGINE_PID 1582712`, no USB, gates còn `BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK`, `20-boot` interrupted ở PATCH + 150s wait, chưa PWND.
- Images: `./build/arch-distro/out/ipad-work-arch-disk-v3.img` + `SHA256SUMS-v3`, `root-v3.ext4`, IPSW `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw` 2.8G. Binaries `~/.local/bin/orchard*`.
- Official `orchardlinux.org/devices/ipad-air-wi-fi`: J71 installs, works touch/WiFi/BT/sound/mic/camera/sạc/sleep/xoay, NOT GPU. `tools/` = `install/launch/run/resize/doctor` + `dfu/recovery/pongo/m1n1` + `fw/board/data`.
- Frontend khác (cùng checkm8, A7 only): `ipwndfu` Python, `gaster` C (Orchard dùng), `checkra1n 0.1337.3` đã thử `Checkmate!` rồi `1281` thay vì `4141` → closed. Không `palera1n` (A8+).
- Giới hạn: `powervr -ENODEV` pixman/llvmpipe, 1GB RAM, NBD qua USB, `--busy-cpu`, sạc tường 12W bắt buộc (laptop 500mA tụt `-1.37A`), không suspend, không camera/USB-host/decode HW. OS vĩnh viễn được, boot exploit vẫn tethered mỗi lần bật nguồn.

## 1. Cửa sổ exploit — lịch cứng 7s (mọi scenario hardware)

```
PATCH -> [0s] RÚT -> [1s] CẮM -> [6s] RÚT -> [7s] CẮM -> [10s] BUÔNG TAY -> PWND ~+5.5s, limit 120s
```

Luật: tay cầm cáp ở `Stage: PATCH`, chỉ làm theo `▶ ACTION [Ns]` + beep. `Stage: PATCH` alone không động. Sau PWND/iBSS rớt mạng là bình thường, không replug. Recovery prompt = Ctrl-C cấm Enter. Mỗi retry cold power-off 10-15s + DFU lại từ tắt máy. Mỗi lần 1 biến (cáp → cổng → reboot → pin).

7 lỗi bash đã note (chi tiết `EXPLOIT-WINDOW-REVIEW-20261216.md`):
1. Blocking watcher `lib/patch.sh:45-79` sleep ~10s + loop 150s trong log loop → miss PWND. Fix: countdown background.
2. 2 lệnh mâu thuẫn: countdown manual vs `do NOT unplug` (`boot-engine.sh:495`) vs auto port-reset 10s x3. Chọn 1.
3. `Press Enter` ở `20-boot.sh:155-160` delay launch vô định. Bỏ ở fast-path.
4. sudo trong cửa sổ (engine detached, không TTY). Fix `sudo -v` ở `10-dfu`.
5. Poll 1s quá thô (`pipeline/lib.sh:660`, `lib/usb.sh:133`), drift 100-300ms/bước. Fix 0.1-0.2s + deadline `%N`.
6. Cache `DFU_DIR` cũ (`20-boot.sh:33-36`) sau trigger đổi tên. Fix tìm lại bằng serial.
7. Neo muộn qua `tail -F + pipe` trễ 0.5-1.5s. Fix thủ cáp ở PATCH.

## 2. Ma trận scenario S0-S9

### S0 — Offline (không cần máy, làm ngay)
```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh
./tests/run-all.sh --quick
./debug/image.sh --hash
./pipeline/run.sh --status; ./debug/state.sh; ./debug/processes.sh
```
Pass: syntax ok, `PASS WARN-only`, hash khớp `SHA256SUMS-v3`, lock FREE.

### S1 — Disk boot baseline frozen (test HW đầu tiên)
Pre: reboot nếu uptime dài, `sudo mkdir -p /run/udev/rules.d; ./scripts/core/orchard-stable.sh setup usb; doctor=ready`, pin ≥40% sạc tường, 1x `1227` writable, không `1281/1014`, tmux, `sudo -v`.
```sh
./pipeline/run.sh --cleanup
./pipeline/run.sh --new-run --mode disk  # starts at 00-preflight; fixes stale image path
```
Bằng chứng: `PWND:[gaster]` (`journalctl -k`), `Now you can boot untrusted images`, `Sending patched iBSS/iBEC`, `Starting m1n1`, `1014`, `30-guest-verify` SSH `tablet@172.16.42.1`, root `/dev/nbd0p2`, `systemctl --failed=0`, `BOOT_OK=1`. Lặp 3x lạnh.

### S2 — Minimal (1 biến)
Như S1 nhưng `--profile minimal` (autoprobe=0, MFI block). Trước đây fail 7.3.6. Chỉ test giả thuyết MFI.

### S3 — Reference (hệ đã cài)
`./pipeline/run.sh --new-run --mode reference` rồi `launch --ibss`. Không image/NBD.

### S4 — Install Omarchy A 0.4.10 (xóa hết, cần S1 BOOT_OK)
```sh
sudo -v
ALLOW_INTERNAL=1 ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml ./pipeline/run.sh install
# 40-wipe ERASE -> 50-poweroff -> 60-dfu -> 70-install -> 80-boot-installed -> 90-verify
```
`INSTALL_OK=1`, `INSTALLED_BOOT_OK=1` (1014+SSH `/dev/asp0n1p2`), `VERIFY_OK=1` (`ID=omarchy`). Giữ IPSW + idevicerestore.

### S5 — Arch v3 nhẹ
S1 với `IMAGE=build/arch-distro/out/ipad-work-arch-disk-v3.img` (default sau `--new-run`). QEMU trước, rồi HW. Check NBD timeout, `labwc+pixman`, không `qs`.

### S6 — checkra1n (không chạm cáp)
`ORCHARD_BOOT_ROUTE=checkra1n ...` Chờ `Checkmate! -> 4141 Pongo -> m1n1`. `1281` = Pongo từ chối → cold DFU. Đang closed.

### S7 — Bare isolation (sau 2x S1 fail)
`gaster` / `ipwndfu -p` trực tiếp trên `1227`, ngoài `run.sh`. Chỉ cần serial PWND.

### S8 — Rollback iPadOS
```sh
./scripts/recovery/idevicerestore-reset.sh  # cần 1281, usbmuxd RUNNING, ERASE, 10-20p
curl -s https://api.ipsw.me/v4/device/iPad4,1?type=ipsw | grep signed
```
`Restore Finished/DONE`, `ideviceinfo` `iPad4,1 12.5.8`. Rồi cold DFU lại.

### S9 — Own / harden (sau mọi 1014+SSH)
`ssh tablet@172.16.42.1`: `uname -a; lsblk; systemctl --failed; free -m; upower -d`, đổi pw/keys, `board j71`, `m1n1 ping`, `dmesg`, `fw build j71`. Target idle RAM<300M, CPU idle>95%.

Failure branches: No `1227` → power/DFU/cáp; `bConfigurationValue` rỗng → power 10-15s cold DFU; PATCH no PWND `-71/-110/-90` → giữ log cáp→cổng→reboot→pin; `1281` đứng → power off cold DFU; `Pongo missing` → logs cold DFU; `12ab` → power off DFU; recovery prompt → Ctrl-C; `running` không process / lock chết → `--cleanup` cold DFU; `doctor NOT ready` → `mkdir /run...; setup usb`; image missing → `--new-run --mode disk`. Cấm: Enter ở recovery, retry không cold DFU, wipe/install <40%, ghi BootROM/iBSS, commit `secrets/logs/state/images`.

Checklist khi cầm máy: S0 → photo cáp/cổng/nguồn → reboot, `setup usb`, `doctor ready`, `sudo -v`, tmux, `--cleanup`, `--status FREE` → cold DFU, `./debug/dfu.sh` 1x `1227` writable → S1 try1 frozen. PWND → S1 x2-3, S5, S9, S4 khi duyệt. No PWND x2 → S7 bare, S2, đổi cáp/hub/nguồn.

## 3. Cài Arch custom vĩnh viễn + port cho agent

Image base `root-v3.ext4` + `ipad-work-arch-disk-v3.img`. Cần trong rootfs: `openssh sudo tmux tailscale networkmanager seatd labwc foot wvkbd mesa vulkan powervr-fw`, user `tablet`, `authorized_keys` agent (600), USB net `10-usb0.network 172.16.42.1/30`, `serial-getty@ttyGS0`, `sshd` key-only sau khi ok, `tailscaled enable`, `tailscale up --authkey --hostname=peng-pad --ssh`, giữ kernel/DTB/m1n1 + `gpu-probe` (pixman default, gles2 khi PASS), hostname `peng-pad`, PARTUUID `e0ce46c1-...`. QEMU multi-user + `systemctl --failed=0` trước HW.

Vì Arch chưa có `index.toml`, dùng thay-root: S1 `PWND → 1014` → RAM payload `run hardware-check --device j71 --ibss` → `blockdev --setrw /dev/asp0n1 && mount asp0n1p2 /mnt/root` → dd/rsync `root-v3` vào → `e2fsck`, sửa PARTUUID `/boot/loader/entries` → umount → `install --from 80-boot-installed` verify root `asp0n1p2` `VERIFY_OK=1`. File nằm vĩnh viễn, lần bật sau vẫn cắm 1 lần chạy `checkm8→iBSS→m1n1`, boot xong rút dùng độc lập. Pin ≥40% sạc tường, `ALLOW_INTERNAL=1` + `ERASE`.

Cable: host `172.16.42.2/30` ↔ `172.16.42.1:22` `cdc_ncm` (`ncm_wait 90` + `guest_wait 120`). Mất NCM tap Home giữ cáp.
```sh
sudo ip addr add 172.16.42.2/30 dev $ifc; sudo ip link set $ifc up; ping -c1 -W1 172.16.42.1
ssh -F /dev/null -i ~/.cache/orchard/private/ssh/id_ed25519 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no tablet@172.16.42.1 'uname -a'
ssh -i agent-peng-pad.key tablet@172.16.42.1
```
Tailscale/WiFi (rút dây vẫn SSH): qua cable `nmcli d wifi connect SSID password PASS` → `tailscale up --authkey --hostname=peng-pad --ssh` → agent `ssh tablet@100.x`. Sau đó `PasswordAuthentication no`, chỉ key, `enable sshd/tailscaled/NetworkManager/seatd`. Agent có 2 path `172.16.42.1` + `100.x`.

Agent GPU headless: `dmesg | grep powervr/drm/z2/tristar/asp; ls /dev/dri/; vulkaninfo --summary`, `cat /proc/cmdline; lsmod; journalctl -t omarchy-gpu-probe`, `WLR_RENDERER=pixman labwc; upower -d; temp`. Vòng `pixman stable ↔ gles2/Zink experimental` đo fps 16-17ms, RAM<300M, CPU idle>95%, %pin/giờ. Mất cả 2 đường: tap Home, check `1014`, `ping`, `tailscale status`, cold DFU.

## 4. Thin-client màn phụ + modules (import SAU own)

Ưu tiên: probe + exploit bằng thin-client (`labwc+foot+tmux`), own completely, rồi mới import. Hiện tại boot chỉ terminal là đúng.

Màn phụ: `wayvnc 0.0.0.0 5900` trên iPad → PC/phone `vncviewer 172.16.42.1:5900` hoặc tailscale-ip:5900. Ngược lại PC gánh nặng: `waypipe ssh user@PC firefox`. Browser local (chậm): `MOZ_ENABLE_WAYLAND=1 LIBGL_ALWAYS_SOFTWARE=1 firefox --kiosk` hoặc `chromium --disable-gpu --kiosk`.

Modules sẵn ở `ipad-config/modules/`, chưa import, chạy trên iPad qua SSH sau probe/exploit:
- `00-base-thin`: labwc foot tmux wvkbd waybar mako seatd wlr-randr brightnessctl pipewire
- `10-net-agent`: openssh tailscale networkmanager (sshd + tailscaled enable, NCM 172.16.42.1, `TS_AUTHKEY` lần đầu)
- `20-display-secondary`: wayvnc waypipe remmina freerdp (autostart-wayvnc :5900)
- `30-browser-kiosk`: firefox chromium (~/bin/browser-kiosk software-render)
- `40-gpu-own`: mesa vulkan powervr-fw (~/bin/gpu-probe-run, test gles2 tay) — chỉ sau probe
- `50-power-own`: upower powertop (~/bin/power-log)
Mỗi module `packages.list + install.sh` idempotent. Thứ tự `00→10→20→30→40→50`.

## 5. Trạng thái + next

Đã xong phần scrape + plan + modules skeleton (`chmod +x` rồi, untracked). Chưa chạy HW vì chưa có máy. Khi cầm máy: `doctor ready + lsusb 1227` → báo để dẫn S1 `0/1/6/7`.

Nguồn: `AGENT-PROMPT-IPAD-BOOT.md`, `DFU-TO-OS.md`, `BOOT-CHAIN.md`, `TEST-PLAN.md`, `INSTALL-INTERNAL-SAFE.md`, `ROLLBACK-IPADOS.md`, `DEVICE.md`, `ARCH-DISTRO.md`, `EXPLOIT-WINDOW-REVIEW-20261216.md`, `OWN-PLAN-MULTI-SCENARIO-20261216.md`, `CUSTOM-INSTALL-AGENT-ACCESS-20261216.md`, `orchardlinux.org/devices/ipad-air-wi-fi`, `tools/docs`.
