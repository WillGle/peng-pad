# Archive: surplus tools kept for reference

Nothing in this folder is part of the active boot, install, debug, test, or
rollback chain. Active tools live in `scripts/`, `debug/`, `pipeline/`, and
`lib/`. Files here are kept unchanged for history and may contain old paths
that assume they still live under `scripts/`; do not run them against the
active pipeline.

Moved here on 2026-12-19 after a tool audit:

- `scripts/hardware/` — old post-boot desktop, touch, GPU and profiling
  helpers from the previous Omarchy/tablet experiments. The active USB
  logging is now the boot engine watchdog.
- `scripts/image/build-tablet-image.sh` — old tablet image build, superseded
  by the minimal desktop image path.
- `scripts/image/fetch-cache.sh` — old Omarchy A 0.4.8 cache fetcher.
- `scripts/image/orchard-install-disk.sh` — old direct `orchard install --disk`
  wrapper, superseded by the pipeline engine.
- `scripts/legacy/` — old automatic launchers, waiters, and unverified
  full-reset/dual-boot helpers; the pipeline is the one entry point.
- `scripts/recovery/{reset-password-recovery,resume-recovery-ram,ram-diagnose,post-recovery}.sh`
  — old password/remote-work recovery helpers not in the current boot/install
  plan. Rollback is `scripts/recovery/idevicerestore-reset.sh`.
- `scripts/bin/orchard` — old proot wrapper used only by legacy scripts;
  `scripts/core/orchard-stable.sh` selects the real host binary.
- `patches/orchard-disklog-0.3.16-timing.patch`,
  `patches/orchard-disklog-0.3.20.patch`,
  `patches/orchard-nopodman-0.3.15.patch` — old tool-build patches for
  comparison/rollback history.
