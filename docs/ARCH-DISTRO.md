# `ipad-work`: the self-built Arch image

The goal is a small Arch Linux ARM userland on top of Orchard's kernel and
boot chain. Orchard's Omarchy A userland is not used here; only its kernel,
device tree, m1n1, and recovery tooling are.

## Artifact

`/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`

- Size: 32,000,000,000 bytes.
- SHA-256: `1b50ea84845440ce7b90bedff8e2b78e6b2d606b80b5e7f35dfa5b1beac41f06`.
- Checksums file: `SHA256SUMS-v3` next to it (also lists `root-v3.ext4`,
  SHA-256 `d68452d4…4003`).

The image is sparse on the host. It is served to the iPad over USB/NBD by
`orchard launch --disk`, so it is not written to NAND for tests.

## Layout

| Partition | Size | Filesystem | Mount |
| --- | --- | --- | --- |
| `p1` | 1 GiB | FAT32 | `/boot` (kernel, initramfs, DTB, `loader/entries`) |
| `p2` | 30.9 GB | ext4 | `/` (Arch Linux ARM aarch64) |

`p1` starts at 1 MiB. The partition UUID of the root in the current image is
`e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`.

## Userland

- Arch Linux ARM aarch64 base, systemd.
- Minimal desktop: labwc + foot + on-screen keyboard + lock; no Quickshell,
  no Omarchy plugins.
- Remote work: ssh, tmux, mosh; optional waypipe/FreeRDP against a remote
  host.
- USB networking: `10-usb0.network` configures `172.16.42.1/30`; a serial
  getty on `ttyGS0` gives a console.
- The package list for a release is `packages.txt`.

## Build and reproduce

- `scripts/rebuild-arch-offline.sh <build-dir> <new-release-dir>` rebuilds a
  release from the pinned `root-v3.ext4`, template image, and package list.
  It checks the pinned hashes first and refuses to overwrite an existing
  output.
- The script injects the USB network unit, the serial udev rule, and the
  serial getty drop-in with `debugfs`, and verifies each edit by reading it
  back.
- A release carries `manifest.json` with source hashes, partition offsets,
  package count, and audit flags (`e2fsck_clean`, `p1_byte_identical`,
  `p2_matches_root_ext4`, `hardware_validated`).

## Known gaps

- **NBD timeout:** the image's own initramfs may still wait forever on an NBD
  request when the USB link drops (`patches/orchard-nbd-timeout.patch`
  prepares a 30 s timeout). Check the boot partition before a long hardware
  run; a stuck write can look like a hang after Linux starts.
- **Hardware validation is partial:** filesystem and checksum checks pass;
  a QEMU boot reached multi-user and SSH over a simulated link. Touch,
  keyboard, Wi-Fi, audio, Bluetooth, heat, and battery drain still need
  hardware runs.
- **GPU:** no usable acceleration in mainline; the desktop renders in
  software.
- **Wi-Fi authorization:** NetworkManager needs a polkit rule for user
  `tablet`, otherwise connecting fails with “Not authorized to control
  networking”.

## Test before writing anything

1. Verify `SHA256SUMS-v3`.
2. Boot the image in QEMU or as a disk file; confirm multi-user and SSH.
3. Boot it on the iPad host-backed with stage `20-boot` (`MODE=disk`,
   `PROFILE=baseline`).
4. Only after that consider installing it to internal storage, following
   [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md).

Historical build notes and measurements are in `docs/history/`
(`ARCH-DISTRO` was rewritten here; older experiment logs remain as evidence).
