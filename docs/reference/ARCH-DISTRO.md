# `ipad-work`: the self-built Arch image

A small Arch Linux ARM userland on top of Orchard's kernel and boot chain. Only the kernel, device tree, m1n1, and recovery tools come from Orchard.

## Files

- Image: `build/arch-distro/out/ipad-work-arch-disk-v3.img`
- Size: 32,000,000,000 bytes
- SHA-256: `1b50ea84845440ce7b90bedff8e2b78e6b2d606b80b5e7f35dfa5b1beac41f06`
- Sums: `SHA256SUMS-v3` next to it; also lists `root-v3.ext4` (SHA-256 `d68452d4…4003`).

The image is sparse on the host. The iPad boots it over USB/NBD from `orchard launch --disk`. Tests do not write it to NAND.

## Layout

| Partition | Size | Filesystem | Mount |
| --- | --- | --- | --- |
| `p1` | 1 GiB | FAT32 | `/boot` (kernel, initramfs, DTB, `loader/entries`) |
| `p2` | 30.9 GB | ext4 | `/` (Arch Linux ARM aarch64) |

`p1` starts at 1 MiB. Root partition UUID: `e0ce46c1-f228-4e4f-9274-4f3b6117ab6f`.

## Userland

- Arch Linux ARM aarch64 with systemd.
- Minimal desktop: labwc + foot + on-screen keyboard + lock. No Quickshell or Omarchy plugins.
- Remote work tools: ssh, tmux, mosh.
- USB network: `10-usb0.network` sets `172.16.42.1/30`; serial getty on `ttyGS0`.
- Package list is `packages.txt`.

## Rebuild

```sh
./scripts/image/rebuild-arch-offline.sh <build-dir> <new-release-dir>
```

The script checks pinned hashes, refuses to overwrite output, adds the USB network unit and serial rules with `debugfs`, calls `pack-tablet-image.sh`, and writes `manifest.json` with hashes and audit flags.

## Known gaps

- **NBD timeout:** the image initramfs may wait forever on an NBD request if USB drops. `patches/orchard-nbd-timeout.patch` sets 30 s but is not built into this image.
- **Hardware checks are partial:** filesystem, checksum, and QEMU boot pass. Real-device touch, keyboard, Wi-Fi, audio, Bluetooth, heat, and battery still need tests.
- **GPU:** no usable speed-up in mainline; the desktop renders in software.
- **Wi-Fi auth:** NetworkManager needs a polkit rule for user `tablet`.

## Test before writing to internal storage

1. Check `SHA256SUMS-v3`.
2. Boot the image in QEMU or as a disk file; confirm multi-user and SSH.
3. Boot it on the iPad host-backed with stage `20-boot` (`MODE=disk`, `PROFILE=baseline`).
4. Only then consider installing to internal storage. Follow [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md).
