# peng-pad

This is an iPad Air 1 (`iPad4,1`, board `j71`, A7 chip, 1 GB RAM) used as a Linux machine.

The one hard rule: **DFU must keep working**. DFU is how Linux gets installed or changed. iPadOS is gone and will not come back. The goal is a full-disk Linux install.

Two systems are tested on real hardware:

1. **Omarchy A**, installed with the official Orchard tools and the checkm8 boot exploit.
2. **A self-built Arch image**, booted from the host over USB/NBD (`mode=disk`).

The boot chain comes first. Distro work starts only when DFU → exploit → iBSS → m1n1 → Linux → SSH works every time.

## Current state (2026-12-07)

- A host-backed `mode=disk` boot worked on 2026-12-06 20:21. It reached PWND, sent iBSS/iBEC/m1n1, showed `05ac:1014`, answered SSH, had root on `/dev/nbd0p2`, and set `BOOT_OK=1`. Run `20261206-152540` is the evidence.
- The setup that worked is frozen for the boot route: `orchard-disklog` SHA-256 `beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX` unset, no `ORCHARD_PORT_RESET_SECONDS` override, and `PATCH_TIMING=auto` (hands off; Orchard resets USB and the port itself). Do not unplug the cable at PATCH: manual unplugs produce `descriptor/start: -19` and break enumeration.
- Later attempts on 2026-12-07 failed before PWND. The checkra1n route was also tried and closed: checkm8 works, the Pongo handover does not. On 2026-12-18 the five manual-unplug attempts reached PATCH and ended in Recovery; the 03:18 hands-off attempt failed after `SETUP` and before `SPRAY`/`PATCH` with `-110` config-read timeouts; the 03:46 hands-off attempt (`20261218-034556`) reached PATCH, re-enumerated as plain `1227`, and ended in Recovery `1281`. These match the ordinary missed-PATCH pattern. Power off, cold DFU, retry unchanged.
- The checkpoint still points at the old image path from before the repo rename. New runs resolve the image from `build/` inside this repo. If a run complains about a missing image, start a new run with `--new-run --mode disk`.

## Run it

```sh
./pipeline/run.sh --status           # read-only: checkpoint, gates, lock
./pipeline/run.sh --list             # stage map for both workflows
./pipeline/run.sh                    # boot chain: 00-preflight .. 30-guest-verify
./pipeline/run.sh --from 10-dfu      # restart the boot chain at DFU

ALLOW_INTERNAL=1 ./pipeline/run.sh install        # wipe/install chain, gated
./pipeline/run.sh --cleanup          # stop the engine, restore host changes
./tests/run-all.sh --quick           # syntax + offline suite + install preflight
```

The pipeline holds one lock (`state/pipeline.lock`) and one checkpoint (`state/pipeline-state.env`). It never retries by itself. See [pipeline/README.md](pipeline/README.md). The current runbook is [docs/AGENT-PROMPT-IPAD-BOOT.md](docs/AGENT-PROMPT-IPAD-BOOT.md).

## Hardware facts

- A7 SoC (`CPID:0x8960`), ECID `000005B42BBEFF90`, Wi-Fi model.
- 1 GB RAM, 1536×2048 display, no working GPU driver in mainline.
- Every cold boot needs a host, a cable, and checkm8 (tethered).
- USB IDs: `05ac:1227` DFU, `05ac:1281` Recovery, `05ac:1014` Orchard Linux.
- USB network: host `172.16.42.2/30`, device `172.16.42.1/30`.

## Documentation

[docs/README.md](docs/README.md) is the index. Current docs are plain English. Old notes stay in `docs/history/` as evidence only.

## Safety

- Never write BootROM or Apple firmware. Only GPT, `/boot`, and `/` change.
- Erase or install needs explicit approval (`ALLOW_INTERNAL=1` + typed `ERASE`).
- Keep the IPSW in `firmware/` and `idevicerestore` ready before any wipe.
