# Scripts: active tools

The pipeline is the only entry point. These are the active helpers used by
`pipeline/`, `debug/`, and `tests/`. Surplus tools are archived under
[`archive/`](../archive/README.md) and are not part of the active chain.

## core/ — active boot and install chain

Called by `pipeline/`, `debug/`, or `tests/`. Do not run by hand except where noted.

| File | Purpose |
| --- | --- |
| `core/boot-ipad.sh` | Guarded wrapper for the boot engine. Only stage `20-boot` may call it. |
| `core/ibss-install-pty.sh` | Installer for Omarchy A over the proven ibss route. Called by stage `70-install`. Destructive. Needs `ERASE`. |
| `core/orchard-stable.sh` | Stable Orchard entry for this NixOS host. Fixes the udev path to `/run`, clears stale RAM SSH keys, sets libusb for gaster, and keeps the frozen disklog binary for boot/install. Used by the engine and by hand for `doctor`, `run`, `launch`. |
| `core/orchard-rule.users` | USB rule file. Installed to `/run/udev/rules.d/70-orchard-installer.rules`. Gives the user the port `disable` control for Orchard port resets and turns on the old enumeration scheme (port quirks bit 0) for `05ac:1227/1281` arrivals, fixing A7 pwned-DFU descriptor/config failures (Orchard #934). |
| `core/setup-udev.sh` | Installs the rule above into `/run`. Needs sudo once. |
| `core/preflight-install.sh` | Read-only preflight for a full-disk install. Checks gates, IPSW hash, rollback files. Used by stage `40-wipe` and tests. |
| `core/preflight-ipad-boot.sh` | Read-only preflight for booting. Checks mode, profile, image. Used by stage `00-preflight` and `debug/preflight.sh`. |
| `core/wipe-asp0n1.sh` | Runs **on the iPad** as root. Wipes the iPadOS GPT on `/dev/asp0n1` only. Called through SSH by stage `40-wipe`. Destructive. |
| `core/usb-dfu-configure.py` | Keeps Apple DFU devices set to config 1 while an exploit runs. Started by the installer. Fixes the unconfigured-DFU state. |
| `core/hwcheck-baseline.sh` | Read-only baseline that runs on the guest over SSH. Called by stage `30-guest-verify`. |

## image/ — Arch image build and offline check

| File | Purpose |
| --- | --- |
| `image/rebuild-arch-offline.sh` | Rebuilds the verified v3 root and disk from pinned inputs. Refuses to overwrite. See `docs/reference/ARCH-DISTRO.md`. Calls `pack-tablet-image.sh`. |
| `image/pack-tablet-image.sh` | Reassembles the Arch disk offline from an ext4 root and a GPT template. Called by `rebuild-arch-offline.sh`. |
| `image/smoke-arch-offline.sh` | Boots the Arch userland in QEMU with Alpine virt assets. No iPad needed. |

## recovery/ — rollback

| File | Purpose |
| --- | --- |
| `recovery/idevicerestore-reset.sh` | Rollback to iPadOS 12.5.8 with `idevicerestore`. Destructive. Needs typed confirm. See `docs/reference/ROLLBACK-IPADOS.md`. |

## Archive

Old hardware/profiling helpers, legacy auto-launchers, old image wrappers, old
recovery flows, the old proot wrapper, and old tool patches were moved to
[`archive/`](../archive/README.md). They are reference-only and are not active
tools anymore.
