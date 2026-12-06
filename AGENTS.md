# iPad Air lab

Start with [the agent handoff](docs/AGENT-PROMPT-IPAD-BOOT.md) for the current
objective, exact Arch image, and live-state checks. The older runbooks document
historical experiments. When they disagree, use the current device state, actual
command line, and timestamped primary logs.

Keep a single active operation on the iPad and preserve logs before any retry.
Separate a completed stock restore from a verified normal boot, and separate an
offline image check from a physical-device test. Obtain explicit authorization
before erasing, flashing, or installing to internal storage.

Run boot and internal install through the staged chain in
[pipeline/](pipeline/README.md): one entry point (`pipeline/run.sh` for boot,
`pipeline/run.sh install` for the gated install), one responsibility per stage,
one checkpoint in `state/pipeline-state.env`, and read-only debug scripts in
`debug/`. Do not run `scripts/boot-ipad.sh`, `scripts/wait-and-*`, or the stage
scripts by hand while the chain exists.
