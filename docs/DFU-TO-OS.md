# DFU → OS: the complete chain

One page for the whole path from an off iPad to a running Linux system. Two
variants share the same exploit: boot a host-backed image (proven 20:21), or
install to internal storage.

## 0. What must be true before starting

- Host: NixOS, `./scripts/orchard-stable.sh doctor` shows `USB access: ready`
  and `usbmuxd: ready` (after a reboot run `sudo mkdir -p /run/udev/rules.d`
  then `./scripts/orchard-stable.sh setup usb`).
- No pipeline/Orchard process is running; `./pipeline/run.sh --list` shows
  `lock: FREE`.
- iPad: `peng-pad`; internal storage has no iPadOS.
- Proven boot config (do not change):
  `orchard-disklog` SHA `beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX` unset,
  no `ORCHARD_PORT_RESET_SECONDS`, no `PATCH_TIMING=auto`.
- Alternative exploit route: `ORCHARD_BOOT_ROUTE=checkra1n` switches the
  installer from gaster/iBSS to checkra1n → PongoOS → m1n1. A7 boards have no
  palera1n route; checkra1n is the other supported one.
- Run the pipeline inside tmux: stage 10 needs sudo and the countdown needs
  your full attention.

## 1. Off → DFU

1. Hold Power 10–15 s until the screen stays black.
2. Hold Power 3 s.
3. Keep Power, press and hold Home 10 s.
4. Release Power, keep Home 5 s.
5. Screen stays black.

Check, from the repo:

```sh
./debug/dfu.sh        # exactly one 05ac:1227, node writable
```

If it reports `1281` (Recovery), the iPad is not off: power off and redo the
sequence from a cold state. A `1281` device cannot start checkm8.

## 2. DFU → PWND (the exploit)

```sh
./pipeline/run.sh --from 10-dfu                  # host-backed boot
# or
ALLOW_INTERNAL=1 ./pipeline/run.sh install       # internal install
```

Stages and what you see:

| Stage | What happens | Evidence |
| --- | --- | --- |
| `10-dfu` | Stop `usbmuxd`, install rule 70, confirm one `1227` | `DFU ready` line |
| `20-boot` / `70-install` | Apply USB profile, start Orchard once | `profile applied`, gaster starts |
| gaster | RESET → SETUP → SPRAY → PATCH | `Stage: …` lines in the Orchard log |
| replug | **You act** on the countdown (below) | `PWND:[gaster]` in `journalctl -k` |
| iBSS/iBEC | Host sends patched Apple stages + device tree | `Sending the patched iBSS/iBEC` |
| m1n1 | Bootloader starts, Linux payload follows | `Starting m1n1` |

### The replug countdown (only actions you take)

`Stage: PATCH` is a STEP, not an action. The bell and ACTION lines start at
gaster's `Unplug and replug the device now` line:

| Line | Do |
| --- | --- |
| `[0s] UNPLUG NOW` | unplug the cable |
| `[1s] PLUG BACK NOW` | plug it back |
| `[6s] UNPLUG AGAIN NOW` | unplug again |
| `[7s] PLUG BACK NOW` | plug it back, then hands off |

PWND appeared ~5.5 s after the second replug in the proven run. Stay
connected: the USB device may drop and return during iBSS.

If the device stays away after the countdown, the watcher waits 20 s and then
stops with a cold-DFU instruction. Do not press Enter at an Orchard recovery
prompt; press Ctrl-C, power off, and start again from a cold DFU.

## 3. PWND → Linux

### 3a. Host-backed image (boot variant, proven)

`20-boot` waits for `05ac:1014` (orchard's USB gadget). Then:

| Stage | Check |
| --- | --- |
| `30-guest-verify` | NCM `172.16.42.2/30`, SSH as `tablet@172.16.42.1`, root `/dev/nbd0p2`, `systemctl --failed` = 0 |
| done | `BOOT_OK=1`, checkpoint `30-guest-verify ok` |

The disk server keeps running to serve the image; that is expected.

```sh
ssh tablet@172.16.42.1
```

### 3b. Internal install (Omarchy A)

`70-install` runs the installer once with the proven exploit binary. Then:

| Stage | Check |
| --- | --- |
| `70-install` | Installer writes GPT, `/boot` (FAT32, 1 GiB), root; `INSTALL_OK=1` |
| `80-boot-installed` | DFU + `launch --ibss`; wait for `1014` and SSH |
| `90-verify` | Root `/dev/asp0n1p2`, `ID=omarchy`, no failed units; `VERIFY_OK=1` |

Exact command (index pinned):

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

Stage 40 asks you to type `ERASE`; stage 70 does not ask again.

## 4. Where it can stop, and what to do

| Symptom | Meaning | Action |
| --- | --- | --- |
| No `1227` in DFU | iPad is off, in Recovery, or cable/port dead | Power off, redo DFU |
| PATCH reached, no PWND | Exploit incomplete; device may answer `1227` but fail config reads (`-110`) | Keep logs, power off, cold DFU, retry |
| Device returns as `1227` without `PWND` | Patch did not land; USB stack may be hung | Same as above |
| `1281` after the attempt | iPad fell back to Recovery | Power off, cold DFU |
| `05ac:12ab` | iOS/restore environment (should not happen on peng-pad) | Power off, DFU |
| Installer exits non-zero | Stage 70 fails, no retry | Preserve logs, cold DFU, rerun `install --from 70-install` |

Never retry without a cold power-off and a fresh DFU. Change one variable per
attempt and record it.

## 5. Success, in one line

```
DFU → PWND:[gaster] → iBSS/iBEC → m1n1 → 05ac:1014 → SSH → root on nbd0p2 or asp0n1p2
```

Boot chain: `BOOT_OK=1`. Internal install: `INSTALL_OK=1`, then
`INSTALLED_BOOT_OK=1`, then `VERIFY_OK=1`.
