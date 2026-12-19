# Internal install: gates, wipe, install, verify

This page is for a full-disk install to internal storage. It deletes everything on the iPad. Read it fully first.

## Stages and gates

| Stage | Job | Gate |
| --- | --- | --- |
| `40-wipe` | Dry run, then wipe only `/dev/asp0n1` | `WIPE_OK` |
| `50-poweroff` | Stop guest and engine; confirm `05ac:1014` is gone | `POWEROFF_OK` |
| `60-dfu` | Enter DFU again; exactly one `05ac:1227` | `DFU2_OK` |
| `70-install` | Run the Orchard installer once | `INSTALL_OK` |
| `80-boot-installed` | Boot the installed system and wait for SSH | `INSTALLED_BOOT_OK` |
| `90-verify` | Check root `/dev/asp0n1p2`, `ID=omarchy`, systemd | `VERIFY_OK` |

Install needs `BOOT_OK=1` and `MODE=disk` in the checkpoint. A stage never runs without its prior gate.

## Safety rules

- `ALLOW_INTERNAL=1` is required **and** you must type `ERASE`. `PIPELINE_ASSUME_YES=1` only skips ready prompts.
- Wipe touches only `/dev/asp0n1`. It never writes BootROM or Apple firmware.
- One try, one installer. Failure stops the chain. No auto retry.
- Keep the IPSW and `idevicerestore` ready before wiping.

## Before you start

1. Confirm the iPad holds nothing you need.
2. Confirm the boot chain worked: host-backed boot reached SSH with no failed units.
3. Confirm the preflight passes:

```sh
./scripts/core/preflight-install.sh --allow-no-device
```

4. Charge the battery. Connect exactly one DFU device. Hold no lock or launcher.

## Run the install

```sh
sudo -v
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install
```

During stage 70, follow the `▶ ACTION` lines. At PATCH use the default manual countdown: `[0s]` unplug, `[1s]` plug, `[6s]` unplug, `[7s]` plug, then hands off. If a Recovery prompt appears, press Ctrl-C, never Enter.

Success: `PWND:[gaster]` → iBSS/iBEC → m1n1 → installer writes GPT, `/boot` (FAT32, 1 GiB), root → `INSTALL_OK=1` → `05ac:1014` → SSH → `VERIFY_OK=1`.

## If it fails

1. Keep `logs/pipeline/<run-id>/`.
2. Stop the engine and restore host state: `./pipeline/run.sh --cleanup`.
3. Power off 10–15 s, enter DFU from off.
4. Change one thing, then resume at the right stage:

```sh
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed
```

## Recovery targets

- Reinstall Omarchy: repeat the install chain.
- Back to iPadOS: [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).
- Boot a host-backed image instead: `./pipeline/run.sh`.
