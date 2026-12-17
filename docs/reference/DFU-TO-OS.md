# DFU to OS: the full chain

One page for the path from an off iPad to a running Linux. Two variants share the same exploit: boot a host-backed image (worked at 20:21), or install to internal storage.

## 0. Before you start

- Host is NixOS. `./scripts/core/orchard-stable.sh doctor` shows `USB access: ready` and `usbmuxd: ready`. After a reboot, run `sudo mkdir -p /run/udev/rules.d` first, then `./scripts/core/orchard-stable.sh setup usb`.
- No pipeline or Orchard process runs. `./pipeline/run.sh --list` shows `lock: FREE`.
- iPad is `peng-pad`. It has no iPadOS.
- Boot route uses the frozen setup. Do not change it: `orchard-disklog` SHA `beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX` unset, no `ORCHARD_PORT_RESET_SECONDS`, no `PATCH_TIMING=auto`.
- Other exploit route: `ORCHARD_BOOT_ROUTE=checkra1n` switches the installer from gaster/iBSS to checkra1n → PongoOS → m1n1. A7 has no palera1n route. checkra1n is the only other option.
- Run the pipeline in tmux. Stage 10 needs sudo. The countdown needs your full attention.

## 1. Off to DFU

1. Hold Power 10–15 s. The screen stays black.
2. Hold Power 3 s.
3. Keep Power. Press and hold Home 10 s.
4. Release Power. Keep Home 5 s.
5. Screen stays black.

Check from the repo:

```sh
./debug/dfu.sh        # exactly one 05ac:1227, node writable, DFU set up
```

If it shows `1281` (Recovery), the iPad is not off. Power off and redo the steps from a cold state. A `1281` device cannot start checkm8.

`DFU is enumerated but unconfigured (no bConfigurationValue)` means the DFU session is broken. gaster fails it with `-110` reads. checkra1n waits forever. Power off 10–15 s and enter DFU again. While an installer runs, `scripts/core/usb-dfu-configure.py` keeps configuration 1 selected on every `1227` that appears, so checkra1n and its Pongo upload can open the device.

## 2. DFU to PWND (the exploit)

```sh
./pipeline/run.sh --from 10-dfu                  # host-backed boot (resume)
# or after a stale/failed checkpoint / to use the verified image fresh:
./pipeline/run.sh --new-run --mode disk
# or
ALLOW_INTERNAL=1 ./pipeline/run.sh install       # internal install
```

Stages and what you see:

| Stage | What happens | Evidence |
| --- | --- | --- |
| `10-dfu` | Stop `usbmuxd`, set rule 70, confirm one `1227`. | `DFU ready` line |
| `20-boot` / `70-install` | Apply USB profile, start Orchard once. | `profile applied`, gaster starts |
| gaster | RESET → SETUP → SPRAY → PATCH. | `Stage: …` lines in the Orchard log |
| replug | **You act** on the countdown (below). | `PWND:[gaster]` in `journalctl -k` |
| iBSS/iBEC | Host sends patched Apple stages + device tree. | `Sending the patched iBSS/iBEC` |
| m1n1 | Bootloader starts. Linux payload follows. | `Starting m1n1` |

### The replug countdown (your only actions)

`Stage: PATCH` is a STEP, not an action. The bell and ACTION lines start at gaster's `Unplug and replug the device now` line:

| Line | Do |
| --- | --- |
| `[0s] UNPLUG NOW` | unplug the cable |
| `[1s] PLUG BACK NOW` | plug it back |
| `[6s] UNPLUG AGAIN NOW` | unplug again |
| `[7s] PLUG BACK NOW` | plug it back, then hands off |

PWND came about 5.5 s after the second replug in the run that worked. Stay connected: the USB device may drop and return during iBSS.

If the device stays away after the countdown, the watcher waits 150 s for gaster or Orchard's own retry. It only stops on the tool's failure lines. Do not press Enter at an Orchard recovery prompt. Press Ctrl-C, power off, and start again from a cold DFU.

### The checkra1n route (no countdown)

`ORCHARD_BOOT_ROUTE=checkra1n` runs checkra1n → PongoOS → m1n1 instead. Do not touch the cable. Orchard powers the port off and on when the device drops. Progress looks like this: checkra1n says `Checkmate!`, then the device must appear as `05ac:4141` (Pongo). A `1281` in between means the Pongo upload was refused. Keep the logs and cold-boot again.

## 3. PWND to Linux

### 3a. Host-backed image (boot variant, worked)

`20-boot` waits for `05ac:1014` (Orchard's USB gadget). Then:

| Stage | Check |
| --- | --- |
| `30-guest-verify` | NCM `172.16.42.2/30`, SSH as `tablet@172.16.42.1`, root `/dev/nbd0p2`, `systemctl --failed` is 0 |
| done | `BOOT_OK=1`, checkpoint `30-guest-verify ok` |

The disk server keeps running to serve the image. That is expected.

```sh
ssh tablet@172.16.42.1
```

### 3b. Internal install (Omarchy A)

`70-install` runs the installer once with the proven exploit binary. Then:

| Stage | Check |
| --- | --- |
| `70-install` | Installer writes GPT, `/boot` (FAT32, 1 GiB), root. `INSTALL_OK=1` |
| `80-boot-installed` | DFU + `launch --ibss`. Wait for `1014` and SSH. |
| `90-verify` | Root `/dev/asp0n1p2`, `ID=omarchy`, no failed units. `VERIFY_OK=1` |

Exact command (index pinned):

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

Stage 40 asks you to type `ERASE`. Stage 70 does not ask again.

## 4. Where it can stop, and what to do

| Symptom | Meaning | Action |
| --- | --- | --- |
| No `1227` in DFU | iPad is off, in Recovery, or cable/port dead | Power off, redo DFU |
| `1227` with empty `bConfigurationValue` | DFU session is broken. The exploit cannot open it. | Power off 10–15 s, cold DFU. `usb-dfu-configure.py` fixes it during a run. |
| PATCH reached, no PWND | Exploit missed. Device may answer `1227` but fail config reads (`-110`). | Keep logs, power off, cold DFU, retry |
| Device returns as `1227` without `PWND` | Patch did not land. USB stack may be hung. | Same as above |
| `1281` after the try | iPad fell back to Recovery | Power off, cold DFU |
| `Pongo did not appear on USB` | checkra1n sent Pongo but the device came back broken or in Recovery | Keep logs. Cold DFU. Rerun the checkra1n route. |
| `05ac:12ab` | Restore or iOS setup (should not happen on peng-pad) | Power off, DFU |
| Installer exits non-zero | Stage 70 fails, no retry | Save logs, cold DFU, rerun `install --from 70-install` |

Never retry without a cold power-off and a fresh DFU. Change one thing per try and write it down.

## 5. Success, in one line

```
DFU → PWND:[gaster] → iBSS/iBEC → m1n1 → 05ac:1014 → SSH → root on nbd0p2 or asp0n1p2
```

Boot chain: `BOOT_OK=1`. Internal install: `INSTALL_OK=1`, then `INSTALLED_BOOT_OK=1`, then `VERIFY_OK=1`.
