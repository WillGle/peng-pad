# Own-the-machine plan — multi-scenario (no device in hand, 2026-12-16)

Goal: exploit A7 checkm8 and own `peng-pad` (iPad4,1 / j71). Scrape info now, test later when device returns. No code changed, no run started.

## 0. Scraped inventory

- Device: iPad Air Wi-Fi A1474, A7 S5L8960X CPID 0x8960, 1GB RAM, 1536x2048, 32GB `/dev/asp0n1`, ECID `000005B42BBEFF90`. iPadOS gone. DFU `1227` only entry. Recovery `1281` transient. Linux gadget `1014`. Pongo `4141` (checkra1n only).
- Good run: `20261206-152540` 20:21 `PWND -> iBSS/iBEC/m1n1 -> 1014 -> SSH -> BOOT_OK=1`. SETUP 0 bytes still passed. 2nd replug `[6s]/[7s]` mattered, PWND ~5.5s after.
- Frozen boot route: `orchard-disklog 0.3.15 beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX` unset, no `ORCHARD_PORT_RESET_SECONDS` override, no `PATCH_TIMING=auto`, port reset default 10s x3, udev trigger narrowed to `05ac`, profile `baseline` (autoprobe=1, one rmmod, no MFI block).
- Current blockers (2026-12-16 host): kernel `7.3.8` untested (good `7.3.6`, bad `7.3.7`), `doctor USB NOT ready` (`/run/udev/rules.d/70` gone after reboot), checkpoint image stale (`.../hardware-lab/build/...` vs real `./build/arch-distro/out/ipad-work-arch-disk-v3.img`), stale `ENGINE_PID 1582712`, no USB device, gates still `BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK`, last `20-boot` interrupted at PATCH countdown + 150s wait, no PWND.
- Images: `./build/arch-distro/out/ipad-work-arch-disk-v3.img` + `SHA256SUMS-v3`, `root-v3.ext4`, IPSW `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw` 2.8G. Binaries: `orchard`, `orchard-disklog`, `orchard-patched`, `orchard-nopodman` in `~/.local/bin`.
- Official: `orchardlinux.org/devices/ipad-air-wi-fi` — J71 installs, works touch/WiFi/BT/sound/mic/camera/charging/sleep/rotation, NOT GPU. `tools/` = `install/launch/run/resize/doctor` + `dfu/recovery/pongo/m1n1` low-level + `fw/board/data`.
- Other frontends (same checkm8, A7 only): `ipwndfu` (axi0mX Python), `gaster` (palera1n C, what Orchard uses), `checkra1n 0.1337.3` (checkm8+Pongo, tried: `Checkmate!` then `1281` not `4141` → closed). No `palera1n` (A8+ only).
- Limits: software render only (`powervr -ENODEV`, pixman/llvmpipe), 1GB RAM, NBD over USB, `--busy-cpu`, wall 12W required (laptop 500mA drains `-1.37A` seen), no suspend, no camera/USB-host/HW-decode.

## 1. Strict exploit window (all hardware scenarios)

```
PATCH -> [0s] UNPLUG -> [1s] PLUG -> [6s] UNPLUG -> [7s] PLUG -> [10s] HANDS-OFF -> PWND ~+5.5s, 120s limit
```

Rules: hands on cable at `Stage: PATCH`, act only on `▶ ACTION [Ns]` beep. `Stage: PATCH` alone = no touch. After PWND/iBSS drops normal, do not replug. Recovery prompt = Ctrl-C never Enter. Cold DFU from off every retry. One change per try. See `docs/EXPLOIT-WINDOW-REVIEW-20261216.md` for 7 bash hazards (blocking watcher, dual ACTION, Enter gate, sudo in window, 1s poll, cached DFU_DIR, late anchor).

## 2. Scenario matrix

### S0 — Offline (no device, do now)
```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh
./tests/run-all.sh --quick
./debug/image.sh --hash
./pipeline/run.sh --status; ./debug/state.sh; ./debug/processes.sh
```
Pass: syntax ok, `PASS WARN-only`, image hash matches `SHA256SUMS-v3`, lock FREE.

### S1 — Disk boot baseline (frozen, first hardware test)
Pre: rebooted host, `sudo mkdir -p /run/udev/rules.d; ./scripts/orchard-stable.sh setup usb; doctor=ready`, wall power ≥40%, one `1227` writable, no `1281/1014`, tmux, `sudo -v`.
```sh
./pipeline/run.sh --cleanup
./pipeline/run.sh --new-run --mode disk --from 10-dfu  # fixes stale image path
# 20-boot: profile baseline, countdown 0/1/6/7
```
Evidence: `PWND:[gaster]` in `journalctl -k`, `Now you can boot untrusted images`, `Sending patched iBSS/iBEC`, `Starting m1n1`, `1014`, `30-guest-verify` SSH `tablet@172.16.42.1`, root `/dev/nbd0p2`, `systemctl --failed=0`, `BOOT_OK=1`. Repeat 3x cold for reliability.

### S2 — Disk boot minimal (comparison, one change)
Same as S1 but `--profile minimal` (autoprobe=0, MFI block). Expected: failed on 7.3.6 before. Tests MFI hypothesis only.

### S3 — Reference boot (installed system, after S1+S4)
`./pipeline/run.sh --new-run --mode reference --from 10-dfu` then `launch --ibss`. No image/NBD. For post-install boot.

### S4 — Internal install Omarchy A 0.4.10 (destructive, needs S1 BOOT_OK)
```sh
sudo -v
ALLOW_INTERNAL=1 ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml ./pipeline/run.sh install
# 40-wipe ERASE -> 50-poweroff -> 60-dfu -> 70-install -> 80-boot-installed -> 90-verify
```
Evidence: `INSTALL_OK=1`, `INSTALLED_BOOT_OK=1` (1014+SSH from `/dev/asp0n1p2`), `VERIFY_OK=1` (`ID=omarchy`). Keep IPSW+idevicerestore ready. `80-boot-installed` from `60-dfu` or `80-` on failure.

### S5 — Arch v3 compare (lightweight own)
S1 with `IMAGE=build/arch-distro/out/ipad-work-arch-disk-v3.img` (default after `--new-run`). QEMU first, then hardware. Checks NBD timeout patch, `labwc+pixman`, no `qs`. For battery/CPU baseline vs Omarchy.

### S6 — checkra1n route (no countdown, closed but retestable)
`ORCHARD_BOOT_ROUTE=checkra1n ./pipeline/run.sh ...` Do NOT touch cable. Expect `Checkmate! -> 4141 Pongo -> m1n1`. `1281` = Pongo refused → cold DFU, keep logs. Last result: closed.

### S7 — Bare exploit isolation (debug, no pipeline)
`gaster` / `ipwndfu -p` directly on `1227` outside `run.sh` to separate watcher/profile/Enter jitter from exploit. Evidence only `PWND` serial. Use after 2x S1 fails.

### S8 — Rollback to iPadOS (recovery, not own)
```sh
./scripts/idevicerestore-reset.sh  # needs 1281 preferred, usbmuxd RUNNING, ERASE, 10-20min
curl -s https://api.ipsw.me/v4/device/iPad4,1?type=ipsw | grep signed
```
Pass: `Restore Finished/DONE`, `ideviceinfo` `iPad4,1 12.5.8`. Then cold DFU again for Linux. Only if Apple still signs.

### S9 — Full own / harden (after any 1014+SSH)
`ssh tablet@172.16.42.1`: `uname -a; lsblk; systemctl --failed; free -m; upower -d`, change pw/keys, `board j71`, `m1n1 ping`, `dmesg`, `fw build j71`, power/GPU notes (software vs `WLR_RENDERER=gles2 renderD128` experimental, 2min startup, 3/3 gate). Target idle: RAM<300M, CPU idle>95%, no `kswapd0>10%`.

## 3. Failure branches (one change, keep logs, cold DFU)

| Symptom | Meaning | Next |
|---|---|---|
| No `1227` | off/recovery/cable/port | power off, redo DFU, change cable/port |
| `1227` empty `bConfigurationValue` | broken DFU session | power 10-15s, cold DFU |
| PATCH no PWND, `-71/-110/-90` | miss, descriptor timeout | keep logs, cable→port→reboot→battery |
| `1227` no PWND returns | patch missed, USB hung | same |
| `1281` stays | fell to Recovery | power off, cold DFU |
| `Pongo did not appear` / `4141` missing | S6 refused | logs, cold DFU |
| `12ab` | restore/iOS setup | power off, DFU |
| recovery prompt | installer fail | Ctrl-C never Enter |
| `running` no process / lock held dead | interrupted | `--cleanup`, cold DFU |
| `doctor USB NOT ready` | /run cleared | `mkdir /run/udev...; setup usb` |
| image missing | stale checkpoint | `--new-run --mode disk` |

## 4. When device in hand — checklist

1. S0 offline pass, photo cable/port/power.
2. Host: reboot if uptime long, `setup usb`, `doctor ready`, `sudo -v`, tmux, `--cleanup`, `--status FREE`.
3. Cold DFU, `./debug/dfu.sh` one `1227` writable.
4. S1 try 1 frozen. Log run-id. If PWND → S1 try 2-3, then S5, then S9, then S4 on approval.
5. If no PWND x2 → S7 bare, then S2 one change, then cable/hub/power swap.
6. Never: Enter at recovery, retry without cold DFU, wipe/install <40%, write BootROM/iBSS, commit `secrets/logs/state/images`.

Sources: `AGENT-PROMPT-IPAD-BOOT.md`, `DFU-TO-OS.md`, `BOOT-CHAIN.md`, `TEST-PLAN.md`, `INSTALL-INTERNAL-SAFE.md`, `ROLLBACK-IPADOS.md`, `DEVICE.md`, `EXPLOIT-WINDOW-REVIEW-20261216.md`, `orchardlinux.org/devices/ipad-air-wi-fi`, `tools/docs/{README,low-level,data-and-firmware}.md`.
