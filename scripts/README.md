# Scripts: what each file does

The pipeline is the only entry point. Most files below are helpers. Read this index before you run anything by hand.

## Active boot and install chain

These are called by `pipeline/`, `debug/`, or `tests/`. Do not run them by hand except where noted.

| File | Purpose |
| --- | --- |
| `boot-ipad.sh` | Guarded wrapper for the boot engine. Only stage `20-boot` may call it. |
| `ibss-install-pty.sh` | Installer for Omarchy A over the proven ibss route. Called by stage `70-install`. Destructive. Needs `ERASE`. |
| `orchard-stable.sh` | Stable Orchard entry for this NixOS host. Fixes the udev path to `/run`, clears stale RAM SSH keys, sets libusb for gaster. Used by the engine and by hand for `doctor`, `run`, `launch`. |
| `orchard-rule.users` | USB rule file. Installed to `/run/udev/rules.d/70-orchard-installer.rules`. Gives the user the port `disable` control for Orchard port resets. |
| `setup-udev.sh` | Installs the rule above into `/run`. Needs sudo once. |
| `preflight-install.sh` | Read-only preflight for a full-disk install. Checks gates, IPSW hash, rollback files. Used by stage `40-wipe` and tests. |
| `preflight-ipad-boot.sh` | Read-only preflight for booting. Checks mode, profile, image. Used by stage `00-preflight` and `debug/preflight.sh`. |
| `wipe-asp0n1.sh` | Runs **on the iPad** as root. Wipes the iPadOS GPT on `/dev/asp0n1` only. Called through SSH by stage `40-wipe`. Destructive. |
| `idevicerestore-reset.sh` | Rollback to iPadOS 12.5.8 with `idevicerestore`. Destructive. Needs typed confirm. See `docs/reference/ROLLBACK-IPADOS.md`. |
| `usb-dfu-configure.py` | Keeps Apple DFU devices set to config 1 while an exploit runs. Started by the installer. Fixes the unconfigured-DFU state. |
| `hwcheck-baseline.sh` | Read-only baseline that runs on the guest over SSH. Called by stage `30-guest-verify`. |
| `lib.sh` | Shared shell helpers for old runbooks. |
| `preflight.sh` | Old read-only preflight. Kept for syntax checks. Use `preflight-ipad-boot.sh` and `preflight-install.sh` instead. |

## Image build

| File | Purpose |
| --- | --- |
| `rebuild-arch-offline.sh` | Rebuilds the verified v3 root and disk from pinned inputs. Refuses to overwrite. See `docs/reference/ARCH-DISTRO.md`. |
| `smoke-arch-offline.sh` | Boots the Arch userland in QEMU with Alpine virt assets. No iPad needed. |
| `build-tablet-image.sh` | Builds a tablet image from the verified Arch v3 root with `ipad-config/tablet`. |
| `pack-tablet-image.sh` | Reassembles the tablet disk offline from an ext4 root and a GPT template. |
| `fetch-cache.sh` | Downloads Omarchy A 0.4.8 artifacts into Orchard's SHA cache. Old version. No device needed. |

## Rollback and recovery helpers

| File | Purpose |
| --- | --- |
| `ram-diagnose.sh` | Read-only check of the installed system from an Orchard RAM payload (root at 172.16.42.1). |
| `resume-recovery-ram.sh` | Continues a password and polkit recovery on an already-running RAM payload. No DFU needed. |
| `reset-password-recovery.sh` | One-DFU recovery: boot RAM Linux, reset the tablet password, add the NetworkManager polkit rule, warm-restart. |
| `post-recovery.sh` | Runs **on the installed system** as root after password recovery. Installs remote-work tools, checks Wi-Fi. |

## Post-boot hardware checks

These run on or against a booted iPad. Read-only unless noted. Not part of the boot chain.

| File | Purpose |
| --- | --- |
| `hwcheck-compare.sh` | Compares desktop load: omactivity vs Firefox vs Quickshell. Stops those three processes for the test. |
| `hwcheck-stress.sh` | Short CPU, RAM, and storage check (SHA, 128 MiB pattern, fsync). Run as tablet. |
| `ipad-inventory.sh` | Lists the current Orchard and Omarchy stack for planning. Takes `[host]`. |
| `ipad-keep-awake.sh` | Holds a logind sleep inhibitor for a test session. Takes `[host]`. |
| `ipad-minimal-desktop.sh` | Runs the minimal labwc desktop on VT2 for a test. Never touches the VT1 session. Takes `[renderer] [seconds]`. |
| `ipad-minimal-test.sh` | Minimal-shell baseline: stops qs, runs a full-screen foot terminal, logs CPU and RAM, restores qs. |
| `ipad-profile-jank.sh` | Frame baseline for the old E1 goal. Read-only. Takes `[host]`. |
| `ipad-pull-timing.sh` | Pulls the `QSG_RENDER_TIMING` log and sums frame pacing. Read-only. |
| `ipad-renderer-test.sh` | Compares labwc renderers with a panel animation. Pauses the session wrapper during the test. |
| `ipad-session.sh` | `status`, `restart-labwc`, or `restart-qs` on the iPad without touching greetd. |
| `ipad-wait-charged.sh` | Waits until the iPad answers and battery is above a level, then runs E1 profiling. |
| `touch-probe.py` | Reads `/dev/input/event2` for 60 s and sums touch events. Runs on the iPad. |
| `touch-under-load.sh` | Touch read under CPU load. Reports apple-z2 resets. |
| `parse-qs-timing.py` | Sums a Qt Quick frame-timing log. Host-side. |
| `labwc-env-exec.py` | Starts labwc with a prior labwc environment and a chosen renderer. |
| `reader-setup.sh` | Runs **on the iPad** as root. Adds zram, fonts, a PDF reader, and browser prefs for 1 GB RAM. |
| `orchard-install-disk.sh` | Old wrapper for `orchard install --disk` (v8, `--busy-cpu`, `--ibss`). Superseded by the pipeline engine. |
| `orchard-disk-arch.sh` | Old waiter that serves the self-built Arch disk after Linux stops. Superseded by the pipeline engine. |

## Legacy auto-launchers — do not run with the pipeline

These wait for DFU and start a launcher or installer by themselves. The pipeline already owns the lock and the device. Two waiters can start two launchers. That is why each file sources `legacy-auto-guard.sh` and refuses to run next to the pipeline.

| File | Purpose |
| --- | --- |
| `legacy-auto-guard.sh` | Shared guard. Blocks old auto-launchers when the pipeline lock is held. |
| `arch-dfu-watchdog.sh` | Old waiter: after Linux stops, stop the v8 launcher and serve the Arch disk. |
| `clean-retry.sh` | Old waiter: waits for a clean unplug and DFU return, then installs with `--busy-cpu`. |
| `hold-home-dfu.sh` | Old helper: software reboot to Recovery while Home is held, then full-reset install. |
| `hold-home-loop.sh` | Old helper: reboot Recovery several times while Home is held, hoping for force-DFU. |
| `ibss-auto-install.sh` | Old waiter: on one cold DFU entry, run the full install over `--ibss`. |
| `ibss-install-only.sh` | **Deprecated.** Use `ibss-install-pty.sh`. The non-PTY form lacked the account-screen handling and fixed USB location `1-1`. |
| `linux-reboot-dfu.sh` | Old helper: reboot RAM Linux while Home is held to land in DFU, then install. |
| `wait-and-diagnose.sh` | Old waiter: DFU, boot a RAM payload, diagnose. |
| `wait-and-hwcheck.sh` | Old waiter: after the iPad returns, launch from DFU if asked, run the baseline. |
| `wait-and-launch-recovery.sh` | Old waiter: DFU, cold-boot the installed Omarchy once over ibss, finish setup. |
| `test-recovery-dfu.sh` | Tests if iBoot can enter DFU from Recovery without buttons. Needs an unlocked, trusted device. |
| `watchdog.sh` | Old watchdog: logs mode changes, prompts for Trust and DFU, starts the full-reset installer in DFU. |
| `install-dual-boot.sh` | Dual-boot try: keep iPadOS, resize APFS, install Omarchy beside it. Needs taps in the Resize APFS app. Not headless. |
| `install-full-reset.sh` | **Unverified.** Full-reset helper that never completed on this iPad. Kept for reference. Use `docs/reference/INSTALL-INTERNAL-SAFE.md` instead. |

## Monitors

Read-only. They log USB and process state. They do not start exploits.

| File | Purpose |
| --- | --- |
| `experiment-monitor.sh` | Logs cached sysfs USB facts, autoprobe, and port state each second. Never reads the USB serial. |
| `kernel-usb-monitor.sh` | Kernel-only USB log. Never reads sysfs, so a dropped device cannot hang it. |
| `restore-watchdog.sh` | Watches an `idevicerestore` run and USB state. Exits when the restore exits. |
| `wait-dfu.sh` | Waits until one Apple DFU device (`05ac:1227`) appears. Run it in a terminal before the button steps. |

## Binary

`scripts/bin/orchard` is a pinned Orchard CLI copy used by the engine. Do not replace it by hand. `orchard-stable.sh` selects the right binary.
