# Multi-scenario plan (updated 2026-12-19)

Short scenario list for taking `peng-pad` from DFU to a usable Linux system.

## S0 — Offline checks (no device)

```sh
./tests/run-all.sh --quick
./tests/check_static.sh
./debug/image.sh --hash
./pipeline/run.sh --status
```

Pass: offline tests pass, static checks pass, image hash matches, lock free.

## S1 — Host-backed boot (first hardware test)

Preconditions: host booted recently, rule 70 installed, one cold-DFU `05ac:1227`, old-scheme quirk ON, charged battery, tmux session.

```sh
./pipeline/run.sh --new-run --mode disk
```

Follow the manual `0 1 6 7` PATCH countdown. Success: `PWND:[gaster]` → iBSS/iBEC → m1n1 → `05ac:1014` → SSH → root `/dev/nbd0p2` → `BOOT_OK=1`.

## S2 — Reliability check

Repeat S1 with cold power-off and fresh DFU. Record each result and log folder. Target: at least three clean cold boots.

## S3 — Installed system boot

After install, boot the internal system with `--mode reference` / `launch --ibss`. Success: SSH and `/dev/asp0n1p2`.

## S4 — Internal install (destructive, approval needed)

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

Stages: `40-wipe` (typed `ERASE`) → `50-poweroff` → `60-dfu` → `70-install` → `80-boot-installed` → `90-verify`. Success gates: `INSTALL_OK=1`, `INSTALLED_BOOT_OK=1`, `VERIFY_OK=1`.

## S5 — Arch image comparison

Boot the verified host-backed Arch image (`build/arch-distro/out/ipad-work-arch-disk-v3.img`) over NBD. Compare boot stability, RAM use, desktop startup, USB/network, and software rendering with Omarchy. See [ARCH-DISTRO.md](../reference/ARCH-DISTRO.md).

## S6 — Rollback

If the device gets stuck or iPadOS is needed, check Apple signing first and run `./scripts/recovery/idevicerestore-reset.sh` with explicit approval. See [ROLLBACK-IPADOS.md](../reference/ROLLBACK-IPADOS.md).

## Rules

- One variable per try; save all logs.
- Cold power-off and fresh DFU after every failure.
- No auto retry; no Enter at Recovery prompts.
- Erase/install needs user approval.
