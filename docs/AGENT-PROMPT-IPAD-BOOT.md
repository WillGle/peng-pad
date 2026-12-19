# Agent handoff — iPad Air 1 boot chain

Last updated: **2026-12-19 13:30**.

## Goal

Device name: **peng-pad**. The one hard rule: **DFU must stay reachable**. iPadOS is gone and will not come back.

1. Make the boot chain reliable on `iPad4,1` / `j71` with Orchard:
   DFU → checkm8/gaster → iBSS/iBEC → m1n1 → Linux → SSH.
2. Install **Omarchy A 0.4.10** to internal storage.
3. Boot the **self-built Arch image** from the host with `launch --disk` and compare it with Omarchy.

The boot chain comes first. No distro work until it works every time.

## Frozen setup — do not change

Keep these for the boot route:

1. Exploit binary: `orchard-disklog` **0.3.15**, SHA-256 `beb8d7a1c4f3f9d67d89fdbf46b8fd583627db41d5c4f82bcab89ae91e73d939`.
   `orchard-stable.sh` must never overwrite it. The host CLI can be newer, but launch/install use this frozen binary.
2. `ORCHARD_GASTER_ABORT_MAX` unset (default 0).
3. `PROFILE=baseline`, full USB `udevadm trigger --subsystem-match=usb`.
4. Default manual `PATCH_TIMING="0 1 6 7"`: at `[0s]` unplug, `[1s]` plug back, `[6s]` unplug, `[7s]` plug back. Plain replug, no Home button during PATCH.
5. Orchard's 10 s port-reset watcher stays enabled (upstream default). Do not export `ORCHARD_PORT_RESET_SECONDS=0`.
6. The watchdog and helper helpers stay on housekeeping CPU 0; gaster uses `--busy-cpu` on core 15.
7. Polling stays at the proven 1 s rate. `PATCH_TIMING=auto` is opt-in only.

## Likely cause of the stuck PATCH → PWND step

All 2026-12-18 failures matched Orchard issue **#934** (same A7 `CPID:0x8960` on `j72`/`j85`):

- gaster reaches `PATCH`, the pwned BootROM comes back, then Linux reports `-71`/`-110` config/descriptor errors and the device falls to Recovery `1281`.
- Cause: Linux's new USB enumeration scheme. The fix is per-port old enumeration: set bit 0 of `/sys/bus/usb/devices/<dev>/port/quirks`.
- Orchard tools 0.4.22+ (`tools#376`) sets this from its udev rule. Kernel 7.3.9 on this host has the per-port switch.

What is in the repo now:

- `scripts/core/orchard-rule.users` matches Orchard 0.4.30's generated rule, including the old-scheme quirk line. It is installed to `/run/udev/rules.d/70-orchard-installer.rules`.
- Stage `10-dfu`, stage `20-boot`, and the engine check and set quirks bit 0 for the DFU port before launch.
- `debug/dfu.sh` and `debug/udev.sh` show old-scheme status.
- Each run writes `usb-watch-<stamp>.log` and `kernel-watch-<stamp>.log` in the run log folder. The watchdog is read-only, pinned to CPU 0, and never opens the USB device.

This fix is **not yet tested on hardware**.

## Live state (checked 2026-12-19 13:22)

- Lock **FREE**; no pipeline, Orchard, installer, or engine process.
- Checkpoint: `20-boot failed`, run `20261218-043641`.
- No Apple USB device connected.
- Host: NixOS, kernel **7.3.9**, booted 2026-12-18 15:25 (~22 h uptime).
- `/run/udev/rules.d` is missing after the reboot; rule 70 is not installed yet. Stage 10 or `./scripts/core/setup-udev.sh` in tmux installs it.
- Host CLI: Orchard **0.4.30** at `~/.local/bin/orchard` and `orchard-patched`. Old 0.3.20 is at `orchard-0.3.20.prev`.

## Next hardware run

Run in tmux, with the iPad off and one cable ready:

```sh
./pipeline/run.sh --new-run --mode disk
```

1. Enter cold DFU when prompted: Power off 10–15 s → connect USB → hold Home+Power ~10 s → release Power, keep Home ~10 s → release when `05ac:1227` appears.
2. Check `./debug/dfu.sh`: it must show `USB port old enumeration scheme ON`.
3. At `Stage: PATCH`, follow the `[0s]/[1s]/[6s]/[7s]` ACTION lines exactly. Never press Enter at a Recovery prompt.
4. Success signs: `Now you can boot untrusted images.` → `PWND:[gaster]` → iBSS/iBEC → m1n1 → `05ac:1014` → stage `30-guest-verify` SSH OK → `BOOT_OK=1`.
5. If it fails: keep all logs, press Ctrl-C, power off, cold DFU. Change only one thing next time.

Useful checks:

```sh
./pipeline/run.sh --status
./debug/state.sh
./debug/processes.sh
./debug/logs.sh
cat /sys/bus/usb/devices/1-2/port/quirks   # odd hex = old scheme on
```

## PATCH and replug

| Orchard log line | What you do |
| --- | --- |
| `Stage: PATCH` | Hold the cable ready; wait for the countdown ACTION lines |
| `Unplug and replug the device now` | Start of the manual countdown |
| `[0s] UNPLUG NOW` / `[6s] UNPLUG AGAIN NOW` | Unplug the cable |
| `[1s] PLUG BACK NOW` / `[7s] PLUG BACK NOW` | Plug it back in, then hands off |
| `Now you can boot untrusted images.` | PWND reached; stay connected |
| `USB port reset ...` | Orchard is power-cycling the port; stay hands off |
| `gave up` / `time limit is up` | Stop, power off, cold DFU, retry only after one change |

`PATCH_TIMING=auto` is an explicit experiment: keep hands off and let Orchard reset USB/port itself.

## After a host reboot

```sh
./scripts/core/orchard-stable.sh setup usb     # needs sudo / tmux
./scripts/core/orchard-stable.sh doctor        # USB access + usbmuxd ready
./pipeline/run.sh --status
```

`scripts/core/orchard-rule.users` is the active rule. `setup-udev.sh` or stage 10 installs it into `/run`.

## Install Omarchy A (approval needed, after a good boot)

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install --from 70-install
```

The chain asks for a typed `ERASE`. It runs once and never retries. Success means `INSTALL_OK=1`, then `80-boot-installed` sees `05ac:1014` and SSH, then `90-verify` checks `/dev/asp0n1p2`, `ID=omarchy`, and systemd.

## Arch image compare (after the boot chain works)

- Image: `build/arch-distro/out/ipad-work-arch-disk-v3.img` (32,000,000,000 bytes, SHA-256 `1b50ea84…1f06`).
- Boot: stage `20-boot`, `MODE=disk`, `PROFILE=baseline`.
- Known gap: the image initramfs may wait forever on NBD (`patches/orchard-nbd-timeout.patch` is not built into the image).

## Evidence and safety

- Good run log: `logs/pipeline/20261206-152540/`.
- Keep every log until the next run finishes.
- Do not edit `docs/history/`; it is evidence only.
- Do not run stage scripts by hand. Do not write BootROM or Apple firmware. Do not commit `secrets/`, images, logs, or `state/`.
