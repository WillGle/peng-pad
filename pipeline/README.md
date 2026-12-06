# Pipeline: one entry point, one lock, one checkpoint

The boot chain and the internal install are stages of a single chain:

```sh
./pipeline/run.sh                 # boot
./pipeline/run.sh install         # internal install (needs BOOT_OK and approval)
```

Stages under `pipeline/stages/` are internal. They refuse to run unless
`run.sh` exported `PIPELINE_LOCK_HELD=1`. `scripts/boot-ipad.sh` is a guarded
wrapper used only by stage `20-boot`.

## Principles

1. **One lock.** Every real run holds `state/pipeline.lock`. `--list` and
   `--status` are read-only and work while another run holds it.
2. **One checkpoint.** `state/pipeline-state.env` is the source of truth for
   both workflows. There is no second install state.
3. **One responsibility per stage.** One log, one gate. A failed stage stops
   the chain; logs and checkpoint are kept. No automatic retry.
4. **Cumulative gates.** `BOOT_OK`, `WIPE_OK`, `POWEROFF_OK`, `DFU2_OK`,
   `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`. `--from` never skips a
   gate.
5. **Safety.** Wipe/install need `ALLOW_INTERNAL=1` and a typed `ERASE`.
   `PIPELINE_ASSUME_YES=1`/`--yes` skip only physical-readiness prompts. The
   wipe touches only `/dev/asp0n1`.
6. **Offline tests never touch the iPad.**

## Log convention

Every script uses `lib/notify.sh`. Levels are fixed:

| Level | Meaning |
| --- | --- |
| `ACTION` | The operator must act now (physical step or command) |
| `STEP` | The script is doing work |
| `INFO` | Context; no action needed |
| `WARN` | Abnormal or risky state |
| `OK` / `FAIL` | Result |
| `DEBUG` | Read-only diagnostics |

`ACTION` stands out: a blank line and a `▶ ACTION` badge on a terminal, a
blank line and a `!` gutter in plain log files. Long messages wrap under the
message column on a terminal and stay on one line in logs. Colour follows
`NOTIFY_COLOR=auto|always|never`; `NO_COLOR=1` disables it; `NOTIFY_WIDTH`
overrides the width.

Stage 70 writes the Orchard TUI to
`logs/pipeline/<run-id>/70-install-console-*.log` so the terminal only shows
pipeline lines.

## Boot chain

| Stage | Job | Debug |
| --- | --- | --- |
| `00-preflight` | Host, kit, and verified image checks; no USB writes | `debug/preflight.sh` |
| `10-dfu` | Rule 70, stop `usbmuxd`, wait for exactly one `05ac:1227` | `debug/dfu.sh` |
| `20-boot` | Apply the USB profile, run the boot engine once, wait for `05ac:1014` | `debug/processes.sh` |
| `30-guest-verify` | Add NCM `172.16.42.2/30`, SSH, check root, baseline; set `BOOT_OK` | `debug/guest.sh` |

`MODE=disk` uses the verified image
`/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`.
There is no silent fallback; a different image must be passed with
`--image`.

## Install chain (gated)

| Stage | Job | Debug |
| --- | --- | --- |
| `40-wipe` | Install preflight, dry-run, wipe only `/dev/asp0n1`; set `WIPE_OK` | `debug/guest.sh` |
| `50-poweroff` | Power off the guest, stop the engine, confirm `1014` is gone | `debug/processes.sh` |
| `60-dfu` | Second DFU entry; set `DFU2_OK` | `debug/dfu.sh` |
| `70-install` | Installer once; PATCH/replug guidance; set `INSTALL_OK` | `debug/processes.sh` |
| `80-boot-installed` | Boot the installed system or DFU + `launch --ibss`; wait for SSH | `debug/processes.sh` |
| `90-verify` | Root `/dev/asp0n1p2`, `ID=omarchy`, systemd health; set `VERIFY_OK` | `debug/guest.sh` |

`80-boot-installed` does not guess the post-install USB state. If it sees
neither `1014` nor `1227` it prints “put the iPad in DFU, then continue”.

## Common commands

```sh
./pipeline/run.sh --list                 # both workflows + checkpoint + lock
./pipeline/run.sh --status               # more detail, still read-only
./pipeline/run.sh                        # boot: continue from the checkpoint
./pipeline/run.sh --from 10-dfu          # force a boot restart at a stage
./pipeline/run.sh --until 30-guest-verify
./pipeline/run.sh --new-run --mode disk  # new run with the verified image
./pipeline/run.sh --new-run --mode disk --image /path/to/image.img

ALLOW_INTERNAL=1 ./pipeline/run.sh install
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 40-wipe
./pipeline/run.sh install --list
./pipeline/run.sh --cleanup              # stop our engine, restore host state
./pipeline/run.sh --cleanup-mfi

./tests/run-all.sh --quick               # syntax + offline suite + preflight
./tests/run-all.sh                       # also hashes the 2.8 GB IPSW
```

`install` refuses to run without `BOOT_OK=1`, `MODE=disk`, or the chosen
image. `--new-run` is boot-only.

Environment: `DFU_WAIT_SECONDS`, `GUEST_WAIT_SECONDS`, `BOOT_WAIT_SECONDS`,
`POWEROFF_WAIT_SECONDS`, `MODE`, `IMAGE`, `PROFILE`, `ALLOW_INTERNAL`,
`PIPELINE_ASSUME_YES`, `ORCHARD_INDEX`, `PATCH_TIMING` (default `0 1 6 7`), `PATCH_START_DELAY`.

## Failure fallback

Do not retry blindly. Keep logs and checkpoint, put the iPad in a known state,
then rerun the right stage:

```sh
./pipeline/run.sh --cleanup

# Power off 10-15 s, then DFU from off:
#   Power 3 s -> keep it and press Home 10 s -> release Power, keep Home 5 s.
# Do not enter DFU from recovery. At PATCH, follow the ACTION line only.

./pipeline/run.sh --from 10-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed
```

`05ac:1281` (Recovery) is a normal transient between iBSS/iBEC and m1n1; the
chain prints one line and keeps waiting for `1014`. If `1281` stays for
minutes, power off and enter DFU from off.

If the iPad boots iOS (`05ac:12ab`), stop the chain, power off, and reboot the
host after many USB resets before trying DFU again. Stage 20 fails fast
instead of waiting out its timeout.

## Debug independently

Everything in `debug/` is read-only and lock-free. Start with
`./debug/all.sh`, then `debug/state.sh` and the stage-specific script. See
[debug/README.md](../debug/README.md).

`pipeline/stages.tsv` is the single manifest: workflow, stage, script,
responsibility, debug script. `run.sh --list` reads it directly. There is no
separate install subchain and no `scripts/install/` directory.
`state/pipeline-host.env` records only reversible host changes (autoprobe, MFI
block, rule 70, usbmuxd); `--cleanup` does not re-enable usbmuxd or delete
rule 70.

Rollback to iPadOS is a separate, authorized operation:
[ROLLBACK-IPADOS.md](../docs/ROLLBACK-IPADOS.md).
