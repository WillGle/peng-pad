# Internal install: gates, wipe, install, verify

This page is for the full-disk install of Omarchy A (or another image) to the
iPad's internal storage. It is destructive. Read it fully before running
anything.

## What the chain does

The pipeline `install` workflow runs six stages, each gated by the previous
one:

| Stage | Job | Gate |
| --- | --- | --- |
| `40-wipe` | Dry-run, then wipe only `/dev/asp0n1` | `WIPE_OK` |
| `50-poweroff` | Stop the guest/engine, confirm `05ac:1014` is gone | `POWEROFF_OK` |
| `60-dfu` | Enter DFU again, exactly one `05ac:1227` | `DFU2_OK` |
| `70-install` | Run the Orchard installer exactly once | `INSTALL_OK` |
| `80-boot-installed` | DFU + `launch --ibss` for the installed system, wait for SSH | `INSTALLED_BOOT_OK` |
| `90-verify` | Root is `/dev/asp0n1p2`, `ID=omarchy`, no failed units | `VERIFY_OK` |

Install refuses to start without `BOOT_OK=1` and `MODE=disk` in the
checkpoint, and refuses to run a stage whose predecessor gate is missing.

## Safety rules

- `ALLOW_INTERNAL=1` must be in the environment **and** `ERASE` must be typed.
  `--yes`/`PIPELINE_ASSUME_YES=1` only skips physical-readiness prompts.
- The wipe touches only `/dev/asp0n1`. It never writes BootROM or Apple
  firmware.
- One attempt, one installer. A failure stops the chain; there is no retry.
- Keep the IPSW and `idevicerestore` ready before wiping.

## Before you start

1. The iPad has no data you need. `backups/` holds the old tablet config and
   package list; `/home/tablet` is gone.
2. The boot chain works: a host-backed boot reached SSH and
   `systemctl --failed` was clean.
3. Apple still signs 12.5.8/16H88 and the IPSW hash matches
   (`scripts/preflight-install.sh` checks this).
4. Battery is charged. The host sees exactly one DFU device and no lock is
   held.

Then, with explicit user approval:

```sh
sudo -v
ALLOW_INTERNAL=1 ./pipeline/run.sh install
```

For the newest release, pass the index explicitly:

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

## During the install

- Stage 70 prints `▶ ACTION` lines only when you must act.
- At PATCH: replug once if it says `device is absent after 1 s`. Stay
  connected after pwned/iBSS.
- If a recovery prompt appears: **Ctrl-C, never Enter**. Power off, cold DFU.
- The installer writes GPT, `/boot` (FAT32, 1 GiB), and root (ext4).

Success looks like: `PWND:[gaster]` → iBSS/iBEC → m1n1 → installer writes →
`INSTALL_OK=1` → `05ac:1014` → SSH → `VERIFY_OK=1`.

## If it fails

1. Preserve the run directory under `logs/pipeline/<run-id>/`.
2. Run `./pipeline/run.sh --cleanup` to stop the engine and restore host
   state (needs sudo, run it in tmux).
3. Power off 10–15 s, enter DFU from off.
4. Change one variable, then continue at the right stage:

```sh
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed
```

`80-boot-installed` does not guess the USB state: if it sees neither `1014`
nor `1227` it prints “put the iPad in DFU, then continue”.

## Recovery targets

- Reinstall Omarchy: repeat the install chain (it replaces the old install).
- Back to iPadOS: [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).
- Boot a host-backed image instead: `./pipeline/run.sh` (boot workflow).
