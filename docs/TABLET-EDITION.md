# ipad-work Tablet Edition

This personal Arch Linux ARM build targets the first-generation iPad Air. It
uses systemd and labwc and starts in the touch launcher. Firefox, Evince,
Thunar, Mousepad, Ristretto and the terminal start on demand.

- Tap Home or swipe up from the bottom handle to open the launcher. Swipe down
  on the launcher or tap Resume app to dismiss it.
- Tap Switch to cycle through open windows. Tap Keyboard to show or hide the
  on-screen keyboard.
- Open Browse for websites, Read for local PDFs, Files for Downloads and
  Documents, Notes for text files, and Photos for images.
- Open Wi-Fi from Home to scan for and connect to a nearby network. For a
  manually configured or enterprise network, use the connection editor.
- The dock and launcher use a software renderer on the A7. The session has
  no desktop animation or resident browser process. Firefox defaults favor
  fewer background processes and tabs. Site isolation remains enabled.

## Build on the host

The build takes the verified Arch v3 ext4 image, a 32 GB GPT image with the
pinned boot partition, and a host QEMU aarch64 user-mode executable. The
current NixOS build uses a Docker Arch container for cross-architecture
package installation. It verifies package signatures and saves the installed
package versions beside the image. The Arch ARM package repository rolls
forward, so future builds may resolve different package versions.

```sh
scripts/build-tablet-image.sh ROOT_V3_EXT4 BOOT_TEMPLATE_IMAGE QEMU_AARCH64 OUTPUT_DIRECTORY
```

The output inherits the personal configuration of the supplied v3 rootfs.
The physical-device recovery checkpoint in [goal.md](../goal.md) still
applies. A QEMU boot exercises the Arch desktop without exercising the
iPad's display, touchscreen, power management, or USB transport.

## 2026-12-05 build

The image, checksum, package list and VM screenshots are in
`build/tablet-release/`. The image uses a sparse file with a 32 GB logical
size. The GPT and ext4 checks passed.

In a 1 GiB QEMU ARM VM, the desktop reached the touch launcher with 624–654 MiB
available and zero swap in use. Pointer drags on the launcher and dock
dismissed and reopened Home. Firefox and the on-screen keyboard rendered
together. Evince, Thunar and Mousepad passed their launch smoke tests.
The VM had networking disabled for these runs.

## Repack the existing release offline

Use the exact ext4 staging artifact for this release and a GPT template with
the pinned v3 boot partition. The packer validates the template, checks ext4,
and compares the packed root partition against the input. It refuses to
overwrite an existing output file.

```sh
mkdir -p build/tablet-reproduced
scripts/pack-tablet-image.sh \
  build/tablet-release/.tablet-build.Jw0ezG/root.ext4 \
  ../build/arch-distro/out/ipad-work-arch-disk-v3.img \
  build/tablet-reproduced/ipad-work-tablet.img
(cd build/tablet-reproduced && sha256sum -c ../tablet-release/SHA256SUMS)
```

This reproduces the disk from frozen inputs. Rebuilding the ext4 filesystem
from packages uses the rolling repository described above and can change
the package versions and image bytes. Both disk copies contain the same
personal device configuration and should be kept private.
