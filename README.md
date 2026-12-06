# iPad Air 1 Linux lab

Goal: turn a first-generation iPad Air (`iPad4,1`, `j71`, A7, 1 GB RAM) into a
usable, touch-friendly Linux device, and compare two systems on real hardware:

1. **Omarchy A** installed with the official Orchard tools and the official
   checkm8/ibss boot exploit.
2. **A self-built Arch image** booted from the host over USB/NBD (`--disk`).

The boot chain comes first. The userland/distro work only starts once
DFU → exploit → iBSS → m1n1 → Linux → SSH works reliably.

## Current state (2026-12-06 18:30 +07)

- **Boot chain blocked at the exploit.** The 17:03, 17:22, and 17:43 attempts
  reached gaster `PATCH` but never reached `PWND:[gaster]`; the iPad stopped
  answering USB descriptors. The port is ruled out (three ports, two
  controllers). The cable and a host reboot are the remaining variables.
- **Host is prepared:** orchard CLI **0.3.20**, `orchard-disklog` rebuilt from
  the same **0.3.20** source with the run-log/`--log`/`/run` fixes, rule USB
  installed, `doctor` ready, tests green.
- **iPad storage is wiped** (`WIPE_OK=1`, `asp0n1` has no partitions). There is
  no iOS and no Linux on it. A failed boot leaves it in DFU; nothing is lost.
- Rollback while Apple signs 12.5.8/16H88: see
  [docs/ROLLBACK-IPADOS.md](docs/ROLLBACK-IPADOS.md).

## Run it

```sh
./pipeline/run.sh --status           # read-only: checkpoint, gates, lock
./pipeline/run.sh --list             # stage map for both workflows
./pipeline/run.sh                    # boot chain: 00-preflight .. 30-guest-verify
./pipeline/run.sh --from 10-dfu      # re-run the boot chain from DFU

ALLOW_INTERNAL=1 ./pipeline/run.sh install        # wipe/install chain, gated
./pipeline/run.sh --cleanup          # stop the engine, restore host changes
./tests/run-all.sh --quick           # syntax + offline suite + install preflight
```

The pipeline holds one lock (`state/pipeline.lock`), keeps one checkpoint
(`state/pipeline-state.env`), and never retries on its own. See
[pipeline/README.md](pipeline/README.md) for every command and
[docs/AGENT-PROMPT-IPAD-BOOT.md](docs/AGENT-PROMPT-IPAD-BOOT.md) for the
current runbook.

## Hardware facts

- A7 SoC (`CPID:0x8960`), ECID `000005B42BBEFF90`, Wi-Fi model.
- 1 GB RAM, 1536×2048 display, no working GPU driver in mainline yet.
- Tethered boot: every cold boot needs a host, a cable, and checkm8.
- USB IDs: `05ac:1227` DFU, `05ac:1281` Recovery, `05ac:1014` Orchard Linux.
- USB network: host `172.16.42.2/30`, device `172.16.42.1/30`.

## Documentation

[docs/README.md](docs/README.md) is the index. Current docs are plain English;
older notes and raw evidence are preserved under `docs/history/`.

## Safety

- Never write BootROM or Apple firmware. Only GPT, `/boot`, and `/`.
- Erasing or installing needs explicit approval (`ALLOW_INTERNAL=1` + `ERASE`).
- Keep the IPSW and `idevicerestore` ready before any destructive step.
