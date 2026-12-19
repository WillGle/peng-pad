# peng-pad

This is an iPad Air 1 (`iPad4,1`, board `j71`, A7 chip, 1 GB RAM) running Linux.

The one hard rule: **DFU must stay reachable**. DFU is how Linux is installed or changed. iPadOS is gone permanently.

The goal is a reliable tethered boot chain, then:

1. Install **Omarchy A 0.4.10** to internal storage with the official `orchard install` flow.
2. Boot the self-built Arch image from the host with `launch --disk` and compare it with Omarchy.

No distro work until DFU → checkm8 → iBSS → m1n1 → Linux → SSH works reliably.

## Current state (2026-12-19)

- A host-backed `mode=disk` boot worked on 2026-12-06 20:21 (run `20261206-152540`): PWND, iBSS/iBEC/m1n1, `05ac:1014`, SSH, root on `/dev/nbd0p2`, `BOOT_OK=1`.
- The next attempts failed after gaster `PATCH` with Linux USB `-71`/`-110` config errors, then Recovery `05ac:1281`.
- The likely cause is Orchard issue **#934** (A7 pwned DFU fails under Linux's new USB enumeration scheme). Orchard tools 0.4.22+ fixes it with a per-port old-scheme quirk. This repo now installs that rule and checks/sets the quirk before launch. **Not yet tested on this iPad.**
- Boot/install still uses the frozen `orchard-disklog` 0.3.15 (`beb8d7a1…d939`). The host CLI was updated to Orchard 0.4.30 for doctor/setup.
- Each boot run now writes a USB/kernel watchdog log. See [docs/AGENT-PROMPT-IPAD-BOOT.md](docs/AGENT-PROMPT-IPAD-BOOT.md).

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

One entry point: `pipeline/run.sh`. One lock: `state/pipeline.lock`. One checkpoint: `state/pipeline-state.env`. It never retries by itself. See [pipeline/README.md](pipeline/README.md) and the current handoff [docs/AGENT-PROMPT-IPAD-BOOT.md](docs/AGENT-PROMPT-IPAD-BOOT.md).

## Hardware facts

- A7 SoC (`CPID:0x8960`), ECID `000005B42BBEFF90`, Wi-Fi model.
- 1 GB RAM, 1536×2048 display, no usable GPU speed-up in mainline.
- Every cold boot needs a host, a cable, and checkm8 (tethered).
- USB IDs: `05ac:1227` DFU, `05ac:1281` Recovery, `05ac:1014` Orchard Linux.
- USB network: host `172.16.42.2/30`, device `172.16.42.1/30`.

## Documentation

[docs/README.md](docs/README.md) is the index. Active docs are short and current; old notes stay in `docs/history/` as evidence only.

## Safety

- Never write BootROM or Apple firmware. Only GPT, `/boot`, and `/` change.
- Erase or install needs explicit approval (`ALLOW_INTERNAL=1` + typed `ERASE`).
- Keep the IPSW in `firmware/` and `idevicerestore` ready before any wipe.
