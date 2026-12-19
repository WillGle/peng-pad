# Pipeline: one entry point, one lock, one checkpoint

Run the boot or install chain from here:

```sh
./pipeline/run.sh                 # boot
./pipeline/run.sh install         # internal install (needs BOOT_OK and approval)
```

Do not run files in `pipeline/stages/` by hand. They refuse to run unless `run.sh` started them.

## Rules

1. **One lock:** `state/pipeline.lock`. `--list` and `--status` are read-only.
2. **One checkpoint:** `state/pipeline-state.env` is the truth for both workflows.
3. **One job per stage:** one log, one gate. A failed stage stops the chain. No auto retry.
4. **Gates add up:** `BOOT_OK`, `WIPE_OK`, `POWEROFF_OK`, `DFU2_OK`, `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`. `--from` never skips a gate.
5. **Wipe/install need approval:** `ALLOW_INTERNAL=1` and typed `ERASE`. Wipe touches only `/dev/asp0n1`.
6. **Offline tests never touch the iPad.**

## Boot chain

| Stage | Job | Debug |
| --- | --- | --- |
| `00-preflight` | Check host, tools, and image. No USB writes. | `debug/preflight.sh` |
| `10-dfu` | Install rule 70, stop `usbmuxd`, wait for one `05ac:1227`, set old-scheme quirk | `debug/dfu.sh` |
| `20-boot` | Apply USB profile, start engine once, wait for `05ac:1014` | `debug/processes.sh` |
| `30-guest-verify` | Set NCM `172.16.42.2/30`, SSH, check root, run baseline. Sets `BOOT_OK`. | `debug/guest.sh` |

`MODE=disk` uses `build/arch-distro/out/ipad-work-arch-disk-v3.img`. Pass another image with `--image`.

## Install chain (gated)

| Stage | Job | Debug |
| --- | --- | --- |
| `40-wipe` | Install preflight, dry run, wipe only `/dev/asp0n1`. Sets `WIPE_OK`. | `debug/guest.sh` |
| `50-poweroff` | Power off guest, stop engine, confirm `1014` gone. Sets `POWEROFF_OK`. | `debug/processes.sh` |
| `60-dfu` | Second DFU entry. Sets `DFU2_OK`. | `debug/dfu.sh` |
| `70-install` | Run installer once. Sets `INSTALL_OK`. | `debug/processes.sh` |
| `80-boot-installed` | Boot installed system and wait for SSH. Sets `INSTALLED_BOOT_OK`. | `debug/processes.sh` |
| `90-verify` | Check `/dev/asp0n1p2`, `ID=omarchy`, systemd. Sets `VERIFY_OK`. | `debug/guest.sh` |

## Common commands

```sh
./pipeline/run.sh --list                 # workflows, checkpoint, lock
./pipeline/run.sh --status               # read-only detail
./pipeline/run.sh --from 10-dfu          # resume boot at DFU
./pipeline/run.sh --new-run --mode disk  # fresh boot with the verified image
ALLOW_INTERNAL=1 ./pipeline/run.sh install
./pipeline/run.sh --cleanup              # stop engine, restore host state
./tests/run-all.sh --quick               # offline checks
```

Settings: `DFU_WAIT_SECONDS`, `GUEST_WAIT_SECONDS`, `BOOT_WAIT_SECONDS`,
`POWEROFF_WAIT_SECONDS`, `MODE`, `IMAGE`, `PROFILE`, `ALLOW_INTERNAL`,
`PIPELINE_ASSUME_YES`, `ORCHARD_INDEX`, `PATCH_TIMING` (default manual `0 1 6 7`;
`auto` is opt-in), `PATCH_START_DELAY`, `BOOT_WATCHDOG` (default on;
`BOOT_WATCHDOG=0` disables the USB/kernel log watchdog).

## PATCH and failures

At `Stage: PATCH`, default manual mode:
`[0s]` unplug → `[1s]` plug → `[6s]` unplug → `[7s]` plug → hands off.
Never press Enter at a Recovery prompt; press Ctrl-C, power off, and cold-DFU.

If a stage fails, keep logs and checkpoint, run `./pipeline/run.sh --cleanup`, power off 10–15 s, then enter DFU from off and resume at the right stage.

Logs are under `logs/pipeline/<run-id>/`. Stage 20 also writes `usb-watch-*.log` and `kernel-watch-*.log` from the read-only watchdog. Debug tools in `debug/` are read-only; start with `./debug/all.sh`. See [debug/README.md](../debug/README.md).

Rollback is separate: [ROLLBACK-IPADOS.md](../docs/reference/ROLLBACK-IPADOS.md).
