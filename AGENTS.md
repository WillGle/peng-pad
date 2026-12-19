# Agent instructions for the iPad lab

This folder turns an iPad Air 1 (`iPad4,1`, board `j71`) into a Linux machine.
Start with [the handoff](docs/AGENT-PROMPT-IPAD-BOOT.md). It has the goal, live state, and next step.

## Rules

1. **Check live state first.** Run `./pipeline/run.sh --status`, `./debug/state.sh`, and `lsusb -d 05ac:`. Do not trust old logs.
2. **One thing at a time.** One pipeline run, one cable, one operator. Save logs before starting something new.
3. **One entry point.** Boot with `./pipeline/run.sh`. Install with `ALLOW_INTERNAL=1 ./pipeline/run.sh install`. Do not run `pipeline/stages/*.sh`, `scripts/core/boot-ipad.sh`, or `scripts/core/ibss-install-pty.sh` by hand.
4. **No auto retry.** A failed stage stops the chain. Power-cycle the iPad, enter a cold DFU, and retry only after changing one thing.
5. **Ask before you wipe.** Erase or install needs user approval, `ALLOW_INTERNAL=1`, and a typed `ERASE`.
6. **Keep secrets out of git.** `secrets/` is ignored. Never print the password or PIN.
7. **Say what ran where.** Mark checks as on-iPad or host-only. Link the log file with a timestamp or line number.

## Layout

```
pipeline/   boot and install chain (the only entry point)
debug/      read-only checks, never change anything
lib/        shared shell helpers
scripts/    active helpers called by stages and tests; see scripts/README.md
archive/    old tools kept for reference only; not active
docs/       current docs in plain English; docs/history/ is old evidence
ipad-config/ files that go on the iPad; see ipad-config/README.md
build/      images, ignored by git
firmware/   IPSW for rollback
state/      checkpoint and host changes, not in git
logs/       run logs, not in git
```

`ip-jb/` is a separate iPhone project. It does not belong here and will move out. Ignore it.

## Host notes

- NixOS host. `/etc` is read-only, so udev rules live in `/run/udev`.
- `sudo` needs a terminal. Run the pipeline in tmux, not from a detached shell.
- The iPad needs a host for every cold boot (tethered checkm8).
