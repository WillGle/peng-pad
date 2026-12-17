# Pipeline: one entry point, one lock, one checkpoint

Run the boot chain or the install chain from here:

```sh
./pipeline/run.sh                 # boot
./pipeline/run.sh install         # internal install (needs BOOT_OK and approval)
```

Do not run files in `pipeline/stages/` by hand. They refuse to run unless `run.sh` started them. `scripts/core/boot-ipad.sh` is only a guard used by stage `20-boot`.

## Rules

1. **One lock.** A real run holds `state/pipeline.lock`. `--list` and `--status` are read-only and work while another run holds it.
2. **One checkpoint.** `state/pipeline-state.env` is the truth for both workflows.
3. **One job per stage.** One log, one gate. A failed stage stops the chain. Logs and checkpoint stay. No auto retry.
4. **Gates add up.** `BOOT_OK`, `WIPE_OK`, `POWEROFF_OK`, `DFU2_OK`, `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`. `--from` never skips a gate.
5. **Wipe and install need approval.** They need `ALLOW_INTERNAL=1` and a typed `ERASE`. The wipe only touches `/dev/asp0n1`.
6. **Offline tests never touch the iPad.**

## Log style

Every script uses `lib/notify.sh`. Levels:

| Level | Meaning |
| --- | --- |
| `ACTION` | You must act now |
| `STEP` | The script is working |
| `INFO` | Context, no action needed |
| `WARN` | Odd or risky state |
| `OK` / `FAIL` | Result |
| `DEBUG` | Read-only detail |

`ACTION` stands out: a blank line plus `▶ ACTION` on a terminal, a blank line plus `!` in a log file. Long lines wrap on screen and stay on one line in logs. Color follows `NOTIFY_COLOR=auto|always|never`. `NO_COLOR=1` turns it off.

Stage 70 writes the Orchard screen to `logs/pipeline/<run-id>/70-install-console-*.log`. Your terminal only shows pipeline lines.

## Boot chain

| Stage | Job | Debug |
| --- | --- | --- |
| `00-preflight` | Check host, tools, and image. No USB writes. | `debug/preflight.sh` |
| `10-dfu` | Set rule 70, stop `usbmuxd`, wait for exactly one `05ac:1227`. | `debug/dfu.sh` |
| `20-boot` | Apply the USB profile, run the boot engine once, wait for `05ac:1014`. | `debug/processes.sh` |
| `30-guest-verify` | Add NCM `172.16.42.2/30`, SSH, check root, run baseline. Sets `BOOT_OK`. | `debug/guest.sh` |

`MODE=disk` uses the verified image
`build/arch-distro/out/ipad-work-arch-disk-v3.img` inside this repo.
There is no silent fallback. Pass another image with `--image`.

## Install chain (gated)

| Stage | Job | Debug |
| --- | --- | --- |
| `40-wipe` | Install preflight, dry run, wipe only `/dev/asp0n1`. Sets `WIPE_OK`. | `debug/guest.sh` |
| `50-poweroff` | Power off the guest, stop the engine, confirm `1014` is gone. | `debug/processes.sh` |
| `60-dfu` | Second DFU entry. Sets `DFU2_OK`. | `debug/dfu.sh` |
| `70-install` | Run the installer once. Sets `INSTALL_OK`. | `debug/processes.sh` |
| `80-boot-installed` | Boot the installed system or DFU + `launch --ibss`. Wait for SSH. | `debug/processes.sh` |
| `90-verify` | Check root `/dev/asp0n1p2`, `ID=omarchy`, systemd health. Sets `VERIFY_OK`. | `debug/guest.sh` |

`80-boot-installed` does not guess. If it sees neither `1014` nor `1227`, it tells you to put the iPad in DFU and continue.

## Common commands

```sh
./pipeline/run.sh --list                 # both workflows + checkpoint + lock
./pipeline/run.sh --status               # more detail, still read-only
./pipeline/run.sh                        # boot: continue from the checkpoint
./pipeline/run.sh --from 10-dfu          # restart the boot at a stage
./pipeline/run.sh --until 30-guest-verify
./pipeline/run.sh --new-run --mode disk  # new run with the verified image
./pipeline/run.sh --new-run --mode disk --image /path/to/image.img

ALLOW_INTERNAL=1 ./pipeline/run.sh install
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 40-wipe
./pipeline/run.sh install --list
./pipeline/run.sh --cleanup              # stop the engine, restore host state
./pipeline/run.sh --cleanup-mfi

./tests/run-all.sh --quick               # syntax + offline suite + preflight
./tests/run-all.sh                       # also hashes the 2.8 GB IPSW
```

`install` needs `BOOT_OK=1`, `MODE=disk`, and the chosen image. `--new-run` is boot-only.

Settings: `DFU_WAIT_SECONDS`, `GUEST_WAIT_SECONDS`, `BOOT_WAIT_SECONDS`,
`POWEROFF_WAIT_SECONDS`, `MODE`, `IMAGE`, `PROFILE`, `ALLOW_INTERNAL`,
`PIPELINE_ASSUME_YES`, `ORCHARD_INDEX`, `PATCH_TIMING` (default `0 1 6 7`,
the proven manual countdown with Home held on each plug-in; `auto` is the
opt-in hands-off Orchard port-reset mode), `PATCH_START_DELAY`.

## When a stage fails

Keep logs and checkpoint. Put the iPad in a known state. Then rerun the right stage:

```sh
./pipeline/run.sh --cleanup

# Power off 10-15 s, then DFU from off (Orchard's steps):
#   connect USB, hold Home+Power together ~10 s, let go of Power,
#   keep holding Home ~10 s; let go when 05ac:1227 appears.
# Do not enter DFU from recovery. At PATCH follow the ACTION countdown:
# hold the cable, unplug at 0/6 s, plug back at 1/7 s while holding Home,
# keep holding Home ~5 s. Auto mode (PATCH_TIMING=auto) is hands off.

./pipeline/run.sh --from 10-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed
```

`05ac:1281` (Recovery) is normal for a short time between iBSS/iBEC and m1n1. The chain prints one line and keeps waiting for `1014`. If `1281` stays for minutes, power off and enter DFU from off.

If the iPad shows iOS (`05ac:12ab`), stop, power off, and reboot the host after many USB resets before you try DFU again. Stage 20 fails fast instead of waiting out its timeout.

## Debug on the side

Everything in `debug/` is read-only and lock-free. Start with `./debug/all.sh`, then `debug/state.sh` and the stage script. See [debug/README.md](../debug/README.md).

`pipeline/stages.tsv` is the manifest: workflow, stage, script, job, debug script. `run.sh --list` reads it. There is no second install chain and no `scripts/install/` folder. `state/pipeline-host.env` records only changes the cleanup can undo (autoprobe, MFI block, rule 70, usbmuxd). `--cleanup` does not turn usbmuxd back on and does not delete rule 70.

Rollback to iPadOS is separate and needs approval: [ROLLBACK-IPADOS.md](../docs/reference/ROLLBACK-IPADOS.md).
