# iPad config: which folder goes where

Files in this folder end up on the iPad. The two live sets look alike but serve different steps. Do not merge them by hand.

## `arch-offline/`

Baked into the Arch image by `scripts/rebuild-arch-offline.sh`.

- `10-usb0.network` sets the device side to `172.16.42.1/30`.
- `70-ipad-work-usb-serial.rules` adds the serial rule.

## `minimal-desktop/` vs `minimal-desktop/distro/`

Both hold the same small desktop (labwc, waybar, foot, on-screen keyboard), but they are used at different times:

- `minimal-desktop/` is the **live test set**. `scripts/ipad-minimal-desktop.sh` copies these files to `/tmp` on a running iPad for a quick desktop test. The VT1 session is never touched.
- `minimal-desktop/distro/` is the **baked-in set**. `scripts/rebuild-arch-offline.sh` copies these files into the image at build time.

They differ on purpose (test vs release). Change the `distro/` copy when you want the next image to change. Change the top copy when you want the next live test to change. `foot.ini` at the top level belongs to the live test set.

## `tablet/`

Older tablet build with a GTK layer-shell dock, launcher, Firefox, reader, file manager, notes, and touch network settings. Built by `scripts/build-tablet-image.sh` from the verified Arch v3 root. Superseded by the minimal desktop for now. Kept because the provision scripts (`provision-rootfs.sh`, `install-overlay.py`) still work.

## `hardware/`

Small on-device helpers. Names say what they do: brightness, rotate and scale output, touch map, keyboard top row, mute switch, power controls, radio policy. Some target Omarchy A, some target the Arch image. Check the file header before you copy one.

## Other files

- `firmware.tar.gz`: firmware blobs carried into the image.
- `labwc-autostart.minimal`, `powervr-exp.conf`, `session-mode`, `thin-dashboard`, `tmux.conf`, `arch-offline`: small session, compositor, and terminal presets used by the scripts above.
