# Documentation

Start with the handoff. It has the current goal and the next step.

| Document | What it answers |
| --- | --- |
| [Agent handoff](AGENT-PROMPT-IPAD-BOOT.md) | Current goal, live state, next step |
| [DFU → OS](reference/DFU-TO-OS.md) | How to go from an off iPad to a running Linux |
| [Boot chain](reference/BOOT-CHAIN.md) | How DFU → checkm8 → iBSS → m1n1 → Linux works |
| [Device](reference/DEVICE.md) | Hardware facts, USB IDs, IP addresses |
| [Internal install](reference/INSTALL-INTERNAL-SAFE.md) | How to wipe and install to internal storage |
| [Rollback](reference/ROLLBACK-IPADOS.md) | How to restore iPadOS 12.5.8 |
| [Test plan](reference/TEST-PLAN.md) | Offline, guest, and hardware tests |
| [Arch image](reference/ARCH-DISTRO.md) | The self-built Arch image and how to rebuild it |
| [Storage](reference/STORAGE.md) | What lives in build/firmware/logs/state and what never enters git |
| [Follow plan](plans/PENG-PAD-FOLLOW-20261216.md) | Single file gathering all current plans |
| [Pipeline](../pipeline/README.md) | Commands for the boot and install chain |
| [Debug](../debug/README.md) | Read-only checks and what each one tells you |
| [Scripts](../scripts/README.md) | What each helper script does |
| [iPad config](../ipad-config/README.md) | Which config folder goes where |

Old notes stay in [`history/`](history/) as evidence. Do not follow them.
They use old paths and old wording. New docs do not repeat them.

Screenshots in `screenshots/` are old evidence from display and touch tests.

## Rules for new docs

- Write short sentences. Say what to do first.
- One page, one job. Link instead of copying.
- Say what was measured, on which machine, and when.
- Keep device results separate from host-only results.
- Do not edit history. Add a new dated file instead.
