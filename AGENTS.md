# Agent instructions for the iPad lab

This directory is the working lab for putting Linux on a first-generation
iPad Air (`iPad4,1`, board `j71`). Start with the
[agent handoff](docs/AGENT-PROMPT-IPAD-BOOT.md); it holds the current
objective, the live-state checks, and the exact next step.

## Working rules

1. **Read live state before acting.** Run `./pipeline/run.sh --status`,
   `./debug/state.sh`, and `lsusb -d 05ac:`. Never infer the device state from
   an old log.
2. **One operation at a time.** One pipeline run, one cable, one operator.
   Stop and preserve logs before starting anything else.
3. **One entry point.** Boot: `./pipeline/run.sh`. Internal install:
   `ALLOW_INTERNAL=1 ./pipeline/run.sh install`. Do not run
   `pipeline/stages/*.sh`, `scripts/boot-ipad.sh`, or
   `scripts/ibss-install-pty.sh` by hand while the chain exists.
4. **No automatic retries.** A failed stage stops the chain. Power-cycle the
   iPad, enter a cold DFU, and retry only after changing one variable.
5. **Ask before destructive actions.** Erasing, wiping, or installing to the
   iPad needs explicit user approval, `ALLOW_INTERNAL=1`, and a typed `ERASE`.
6. **Keep secrets out of git and logs.** `secrets/` is ignored. Never print
   the password or PIN.
7. **Label hypotheses.** Say which checks ran on the iPad and which ran
   offline. Link the primary log with a timestamp or line number.

## Layout

```
pipeline/   staged boot/install chain (the only entry point)
debug/      read-only diagnostics
lib/        shared shell helpers (notify, usb, host, patch, image)
scripts/    operator scripts called by stages, plus rollback helpers
docs/       current docs (English); docs/history/ = evidence, older language
state/      checkpoint, host changes, history (not in git)
logs/       evidence (not in git)
build/      images (not in git)
```

## Environment notes

- NixOS host; `/etc` is read-only, so udev rules live in `/run/udev`.
- `sudo` needs a terminal: run the pipeline in tmux, not from a detached
  shell.
- The iPad needs a host for every cold boot (tethered checkm8).
