# peng-pad

This project is **peng-pad** (penguine pad): a first-generation iPad Air
(`iPad4,1`, `j71`, A7, 1 GB RAM) used as a Linux device.

The only hard requirement from 2026-12-06 on: **DFU must stay reachable** so
Linux can be installed or changed at any time. iPadOS is gone and will not be
restored; a full-disk Linux install is the target. Everything else (iPadOS
fallback, dual boot, iPadOS data) is out of scope.

Two systems are compared on real hardware:

1. **Omarchy A** installed with the official Orchard tools and the official
   checkm8/ibss boot exploit.
2. **A self-built Arch image** booted from the host over USB/NBD (`--disk`).

The boot chain comes first. The userland/distro work only starts once
DFU → exploit → iBSS → m1n1 → Linux → SSH works reliably.

## Current state (2026-12-06 20:21 +07)

- **Boot chain proven on hardware.** A host-backed `mode=disk` boot reached
  PWND, sent iBSS/iBEC/m1n1, enumerated `05ac:1014`, answered SSH, had root
  `/dev/nbd0p2`, zero failed units, and set `BOOT_OK=1` (run
  `20261206-152540`).
- **The working setup is frozen; do not change it for the boot route:**
  `orchard-disklog` SHA-256 `beb8d7a1…d939`, `ORCHARD_GASTER_ABORT_MAX`
  unset, no `ORCHARD_PORT_RESET_SECONDS`, no `PATCH_TIMING=auto`, and the
  manual countdown `[0s] unplug, [1s] plug, [6s] unplug, [7s] plug`.
  The 20:21 run used USB path `1-2`, so the port is not part of the recipe.
- **The Arch disk server is still running** to serve the booted guest. That
  is expected and is why the install preflight refuses while it is up.
- **Next:** two more cold boots with the same setup (goal asks for three),
  then either install Omarchy A 0.4.10 to internal storage or compare the
  running Arch image. Rollback while Apple signs 12.5.8/16H88:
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
