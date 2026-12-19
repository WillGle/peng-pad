# peng-pad current plan (updated 2026-12-19)

Goal: get one reliable boot, then install Omarchy A to internal storage and compare the self-built Arch image.

## Frozen boot route

- Exploit binary: `orchard-disklog` 0.3.15, SHA-256 `beb8d7a1…d939`.
- `PROFILE=baseline`; `ORCHARD_GASTER_ABORT_MAX` unset.
- Default manual PATCH timing `0 1 6 7`, plain replug, no Home button during PATCH.
- Orchard's 10 s port-reset watcher stays enabled.
- Helpers/watchdog are pinned to CPU 0; gaster uses core 15 via `--busy-cpu`.

## Current blocker and fix

The 2026-12-18 failures matched Orchard issue **#934**: after gaster `PATCH`, the pwned BootROM fails Linux USB enumeration (`-71`/`-110`) and falls to Recovery `1281`. The fix is the per-port old USB enumeration scheme (bit 0 of `port/quirks`), as done by Orchard tools 0.4.22+.

This repo now:

- installs the matching rule 70 with the old-scheme line,
- sets/checks the quirk on the DFU port in stages 10 and 20 before launch,
- logs old-scheme state and USB/kernel activity with the watchdog.

The fix is ready but **not yet tested on hardware**.

## Hardware run sequence

1. Host is ready on kernel 7.3.9; run in tmux. After a reboot, run `./scripts/core/setup-udev.sh` or let stage 10 install rule 70.
2. Cold DFU from an off iPad. `./debug/dfu.sh` must show old-scheme quirk ON.
3. Run `./pipeline/run.sh --new-run --mode disk`.
4. At `PATCH`: `[0s]` unplug, `[1s]` plug, `[6s]` unplug, `[7s]` plug, then hands off.
5. Save evidence: `PWND:[gaster]`, `Now you can boot untrusted images`, iBSS/iBEC/m1n1, `05ac:1014`, SSH, root `/dev/nbd0p2`, `BOOT_OK=1`.
6. Repeat cold boots until the chain is reliable.

## After a successful boot

- **Install Omarchy A 0.4.10:** need explicit approval, `ALLOW_INTERNAL=1`, typed `ERASE`. Run `ALLOW_INTERNAL=1 ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml ./pipeline/run.sh install`. See [INSTALL-INTERNAL-SAFE.md](../reference/INSTALL-INTERNAL-SAFE.md).
- **Compare Arch image:** boot `build/arch-distro/out/ipad-work-arch-disk-v3.img` with `--mode disk`; verify QEMU/NBD behavior first. See [ARCH-DISTRO.md](../reference/ARCH-DISTRO.md).
- **Rollback:** keep the IPSW and `scripts/recovery/idevicerestore-reset.sh` ready while Apple signs 12.5.8.

## Safety

- One change per try; keep every log; cold DFU after every failure.
- Never press Enter at a Recovery prompt. Use Ctrl-C, power off, cold DFU.
- Erase/install needs user approval.
