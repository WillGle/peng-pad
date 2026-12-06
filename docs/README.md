# Documentation

All current docs are in plain English. Historical notes keep their original
language and live in [`history/`](history/) for evidence only.

## Start here

| Document | What it answers |
| --- | --- |
| [Agent handoff](AGENT-PROMPT-IPAD-BOOT.md) | Current objective, live-state checks, exact next steps |
| [DFU → OS](DFU-TO-OS.md) | One-page end-to-end runbook from off to a running system |
| [Boot chain](BOOT-CHAIN.md) | How DFU → checkm8 → iBSS → m1n1 → Linux works on this iPad |
| [Device](DEVICE.md) | Hardware facts, USB IDs, IP addresses, serial numbers |
| [Internal install](INSTALL-INTERNAL-SAFE.md) | Gates, wipe, install, verification, rollback |
| [Rollback](ROLLBACK-IPADOS.md) | Restoring iPadOS 12.5.8 with `idevicerestore` |
| [Test plan](TEST-PLAN.md) | Offline, RAM-payload, and hardware tests |
| [Arch distro](ARCH-DISTRO.md) | The self-built Arch image and how it is produced |
| [Pipeline](../pipeline/README.md) | Operator commands for the staged boot/install chain |
| [Debug](../debug/README.md) | Read-only scripts and the question each one answers |

## Rules for new docs

- Write in plain English: short sentences, active voice, no marketing.
- One document, one job. Link instead of repeating.
- State what was measured, on which hardware, and when. Separate offline
  results from physical-device results.
- Do not rewrite history in place. Add a new dated note or put the old file in
  `history/`.
