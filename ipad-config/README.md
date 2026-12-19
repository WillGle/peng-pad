# iPad config: which folder goes where

Files in this folder end up on the iPad. The two live sets look alike but serve different steps. Do not merge them by hand.

## system/ — baked into the image or the device

- `system/arch-offline/` — baked into the Arch image by `scripts/image/rebuild-arch-offline.sh`:
  `10-usb0.network` sets the device side to `172.16.42.1/30`,
  `70-ipad-work-usb-serial.rules` adds the serial rule.
- `system/hardware/` — on-device helpers. Names say what they do: brightness, rotate and scale output, touch map, keyboard top row, mute switch, power controls, radio policy. Some target Omarchy A, some target the Arch image. Check the file header before you copy one.
- `system/firmware.tar.gz` — firmware blobs carried into the image.

## desktop/ — minimal labwc session

- `desktop/minimal-desktop/` — the small desktop (labwc, waybar, foot, on-screen keyboard). It holds both the **live test set** (top level: copied by the archived `archive/scripts/hardware/ipad-minimal-desktop.sh` to `/tmp` on a running iPad for a quick desktop test; the VT1 session is never touched) and `distro/` (the **baked-in set** copied by `scripts/image/rebuild-arch-offline.sh` into the image at build time). They differ on purpose (test vs release). Change the `distro/` copy when you want the next image to change. Change the top copy when you want the next live test to change.
- `desktop/foot.ini` belongs to the live test set. `desktop/labwc-autostart.minimal`, `desktop/powervr-exp.conf`, `desktop/session-mode`, `desktop/thin-dashboard`, `desktop/tmux.conf` are small session, compositor, and terminal presets used by the scripts above.

## modules/ — post-boot imports (thin client first)

One folder per module, each with `packages.list` + `install.sh` (idempotent, run on the iPad over SSH **after** probe/exploit/own). Import order: `00-base-thin` → `10-net-agent` → `20-display-secondary` → `30-browser-kiosk` → `40-gpu-own` → `50-power-own`. See `docs/plans/PENG-PAD-FOLLOW-20261216.md` §4.

## legacy/tablet/ — old tablet build, kept for reference

Older tablet build with a GTK layer-shell dock, launcher, Firefox, reader, file manager, notes, and touch network settings. Built by the archived `archive/scripts/image/build-tablet-image.sh` from the verified Arch v3 root. Superseded by the minimal desktop. Kept because the provision scripts (`provision-rootfs.sh`, `install-overlay.py`) still work.
