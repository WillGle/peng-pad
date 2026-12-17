# DFU to OS: the full chain

One page for the path from an off iPad to a running Linux. Two variants share the same exploit: boot a host-backed image (worked at 20:21), or install to internal storage.

## 0. Before you start

- Host is NixOS. `./scripts/core/orchard-stable.sh doctor` shows `USB access: ready` and `usbmuxd: ready`. After a reboot, run `sudo mkdir -p /run/udev/rules.d` first, then `./scripts/core/orchard-stable.sh setup usb`.
- No pipeline or Orchard process runs. `./pipeline/run.sh --list` shows `lock: FREE`.
- iPad is `peng-pad`. It has no iPadOS.
- Default PATCH timing is the proven manual `PATCH_TIMING="0 1 6 7"` countdown: at `[0s]` unplug; at `[1s]` plug back; at `[6s]` unplug again; at `[7s]` plug back, then stay connected. Plain replug, no Home-button action (Home+Power belongs to entering DFU). The post-PATCH window before Recovery is ~3 s, so follow the ACTION lines immediately. Orchard's 10 s port-reset watcher stays enabled (upstream default) in both timings: in the proven 20:21 run PWND arrived via Orchard's port power-cycle ~12 s after PATCH, and run `20261218-042506` missed PWND with it disabled.
- `PATCH_TIMING=auto` is opt-in: keep hands off; gaster resets USB itself and Orchard's port-reset watcher toggles the port after 10 s if the device has not returned. Do not mix auto mode with manual replug.
- The manual countdown runs in a detached helper pinned to housekeeping CPU 0. Log readers, tails, polls and the USB-config helper are also pinned off gaster's `--busy-cpu` core (core 15), and USB polls run at 1 s.
- Other exploit routes: `ORCHARD_BOOT_ROUTE=checkra1n` switches the installer from gaster/iBSS to checkra1n → PongoOS → m1n1. A7 has no palera1n route. checkra1n is the only other option.
- Run the pipeline in tmux. Stage 10 needs sudo. At PATCH follow the script's ACTION lines: manual replug countdown by default, or keep hands off with `PATCH_TIMING=auto`. Never press Enter at an Orchard recovery prompt.

## 1. Off to DFU

1. Hold Power 10–15 s. The screen stays black.
2. Connect the USB data cable.
3. Hold Home and Power together ~10 s.
4. Let go of Power, keep holding Home ~10 s.
5. Let go when the host sees `05ac:1227`; the screen stays black.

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
| PATCH | `Stage: PATCH` and gaster's `Unplug and replug` line start the manual 0/1/6/7 countdown: at 0/6 s unplug, at 1/7 s plug back. Orchard's 10 s port-reset watcher stays enabled and may power-cycle the port (~12 s after PATCH in the proven run) if the device has not returned. `PATCH_TIMING=auto` instead keeps hands off throughout and lets Orchard's watcher toggle the xHCI port up to 3 times. | `Now you can boot untrusted images.`, then `PWND:[gaster]` in `journalctl -k` |
| iBSS/iBEC | Host sends patched Apple stages + device tree. | `Sending the patched iBSS/iBEC` |
| m1n1 | Bootloader starts. Linux payload follows. | `Starting m1n1` |

### PATCH and replug

`gaster` is an upstream tool: its `Unplug and replug the device now (at least
2 times)` line is the trigger for the default manual countdown.

**Manual mode (default):**

1. When `Unplug and replug the device now` appears in the Orchard log, the script starts a detached countdown helper.
2. `[0s] UNPLUG NOW` -> unplug the cable.
3. `[1s] PLUG BACK NOW` -> plug back in.
4. `[6s] UNPLUG AGAIN NOW` -> unplug again.
5. `[7s] PLUG BACK NOW (then hands off)` -> plug back in, then leave the cable connected.
6. The helper watches USB for `PWND:[gaster]` / iBSS until the grace window ends. If it reports failure, press Ctrl-C (never Enter at a recovery prompt), power off, and cold-DFU again.

The physical window after PATCH is only ~3 s before the device falls to Recovery, so follow the ACTION lines immediately. During the countdown, stale Orchard state lines are suppressed and no extra replug prompt is printed. Orchard's 10 s port-reset watcher stays enabled in manual mode too: if the device has not re-enumerated after the replugs, Orchard power-cycles the port itself (that is what delivered PWND in the proven run); keep hands off while it does.

**Opt-in hands-off mode (`PATCH_TIMING=auto`):**

1. gaster calls `libusb_reset_device` itself and loops on `05ac:1227`.
2. If the device is still absent after 10 s, Orchard toggles the writable `/sys/.../port/disable` control off for 0.5 s and on again, up to 3 times, waiting 5 s between tries.
3. Keep hands off the cable; the script relays Orchard's USB and port-reset messages. A physical unplug in this mode interrupts enumeration.
4. When the boot ROM returns as `05ac:1227` with `PWND:[gaster]`, gaster prints `Now you can boot untrusted images.` and Orchard sends iBSS.

On 2026-12-18 the five old manual attempts (02:09–02:45) all have `-19` (ENODEV) after PATCH; they used the old bare unplug/plug prompt without Home-hold and while Orchard's port reset was still active, and all ended in Recovery `1281`. The 03:18 auto attempt (`20261218-031728`) failed after `SETUP` and before `SPRAY`/`PATCH` with `Waiting for the USB handle` and `-110` config-read timeouts. The 03:46 and 03:57 auto attempts (`20261218-034556`, `20261218-035646`) reached PATCH, then re-enumerated as plain `1227` with `-110` timeouts, blocked Orchard's port reset for ~54 s, and ended in Recovery `1281` or device loss. Correction: the 04:25 run (`20261218-042506`) then tried the opposite guess — manual mode with invented Home-hold replug text and Orchard port reset disabled (`ORCHARD_PORT_RESET_SECONDS=0`) — and also missed PWND (zero port-reset lines in the orchard log; kernel `-110`/`-90` enumeration stalls after the replugs; 120 s limit). Both guesses are reverted: plain proven replug text, port reset back at the upstream default, manual timing default, watchers/tails/polls/helpers pinned to housekeeping CPU 0, polling at the proven 1 s rate. Note all 2026-12-18 attempts ran on kernel 7.3.9 after the Dec 17 reboot, while the proven Dec 6 boots predate it; if the reverted script still misses, a host reboot (fresh USB state) or an older retained generation (gen37, kernel 7.3.8; the 7.3.6 generation named in preflight is no longer retained) is the next single variable.

If the device stays absent, do not press Enter at a recovery prompt: press Ctrl-C, power off 10–15 s, and start again from a cold DFU.

### The checkra1n route (hands off)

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
| `Waiting for the USB handle` after `SETUP` | Gaster lost the device before `SPRAY`; kernel shows `-110` config-read timeouts. | Keep abort default 0, keep logs, power off, cold DFU, retry unchanged |
| PATCH reached, no PWND | Exploit missed. Device may answer `1227` but fail config reads (`-110`); `-19` means a physical unplug interrupted enumeration. | Keep logs, power off, cold DFU. Default manual mode: follow the 0/1/6/7 countdown and hold Home ~5 s on each plug-in. If you opted into `PATCH_TIMING=auto`, keep hands off. |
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
