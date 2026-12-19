# DFU to OS: the full chain

This page covers going from an off iPad to running Linux: either boot the host-backed disk image or install to internal storage.

## Before you start

- Host is NixOS. Run in **tmux** because stage 10 needs sudo and prints actions.
- Check host readiness after a reboot:

```sh
./scripts/core/orchard-stable.sh setup usb
./scripts/core/orchard-stable.sh doctor   # USB access: ready
./pipeline/run.sh --list                  # lock: FREE
```

- Run `./debug/dfu.sh` when the iPad is in DFU. It should show exactly one `05ac:1227`, a writable node, and `USB port old enumeration scheme ON`.
- If the quirk is OFF, stage 10/20 sets it automatically. You can also run `./scripts/core/setup-udev.sh` once.

## 1. Enter cold DFU

1. Hold Power 10–15 s until the screen stays black.
2. Connect the USB data cable.
3. Hold Home and Power together about 10 s.
4. Release Power; keep holding Home about 10 s.
5. Release Home when `05ac:1227` appears. The screen stays black.

`1281` means Recovery: the iPad was not off. Power off and repeat from step 1. `1227` with an empty `bConfigurationValue` is a broken DFU session: power off and cold-DFU again.

## 2. Run the chain

```sh
./pipeline/run.sh --new-run --mode disk     # host-backed boot
# or continue from an existing checkpoint:
./pipeline/run.sh --from 10-dfu
# or install to internal storage (needs approval):
ALLOW_INTERNAL=1 ./pipeline/run.sh install
```

What happens:

| Stage | What happens | Evidence |
| --- | --- | --- |
| `10-dfu` | Stops usbmuxd, installs rule 70, confirms one `1227`, sets old-scheme quirk | `DFU ready` |
| `20-boot` / `70-install` | Applies USB profile and starts Orchard once | `profile applied` |
| gaster | RESET → SETUP → SPRAY → PATCH | `Stage: ...` lines |
| PATCH | Manual replug countdown `0/1/6/7` (or hands-off auto mode) | `Now you can boot untrusted images.` |
| iBSS/iBEC | Patched Apple stages and device tree are sent | `Sending the patched iBSS/iBEC` |
| m1n1 | Bootloader starts Linux | `Starting m1n1` |

## 3. PATCH timing

Default manual mode:

1. At `Stage: PATCH`, hold the cable ready.
2. `[0s] UNPLUG NOW` → unplug.
3. `[1s] PLUG BACK NOW` → plug back in.
4. `[6s] UNPLUG AGAIN NOW` → unplug again.
5. `[7s] PLUG BACK NOW` → plug back in, then leave it connected.
6. Stay hands off and wait for PWND/iBSS. Orchard's 10 s port-reset watcher may power-cycle the port if the device does not return.

`PATCH_TIMING=auto` is an explicit experiment: keep hands off the entire time and let Orchard reset the USB port itself. Do not mix it with manual replug.

Never press Enter at an Orchard Recovery prompt. Press Ctrl-C, power off, and start from a cold DFU.

## 4. Reach Linux

Host-backed boot (`mode=disk`):

- `20-boot` waits for `05ac:1014` (Orchard USB gadget).
- `30-guest-verify` sets NCM `172.16.42.2/30`, SSHes as `tablet@172.16.42.1`, checks root `/dev/nbd0p2` and `systemctl --failed`.
- Success sets `BOOT_OK=1`.

Internal install (Omarchy A):

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

Stage 40 asks for typed `ERASE`. Stages 70/80/90 run installer, boot installed system, and verify `ID=omarchy`, `/dev/asp0n1p2`, and systemd. Success sets `INSTALL_OK=1`, `INSTALLED_BOOT_OK=1`, `VERIFY_OK=1`.

## 5. Troubleshooting

| Symptom | Meaning | Action |
| --- | --- | --- |
| No `1227` | iPad off, in Recovery, or cable/port issue | Power off, redo DFU |
| `1227` with no `bConfigurationValue` | Broken DFU session | Power off 10–15 s, cold DFU |
| `Waiting for the USB handle` after SETUP | gaster lost the device before SPRAY | Keep logs, cold DFU, retry unchanged |
| PATCH reached, no PWND | Exploit missed; kernel may show `-71`/`-110` | Keep logs, cold DFU, change one thing |
| Device returns as `1227` without PWND | Patch did not land or USB stack hung | Cold DFU |
| `1281` after the try | Fell back to Recovery | Power off, cold DFU |
| `05ac:12ab` | Restore/iOS state (should not happen) | Power off, DFU |

One line of success:

```
DFU → PWND:[gaster] → iBSS/iBEC → m1n1 → 05ac:1014 → SSH → root on nbd0p2 or asp0n1p2
```
