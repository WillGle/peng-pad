# Storage: what lives where

All paths below are ignored by `.gitignore` and stay on the host only.

## Ignored roots (never commit)

| Path | What | Safe to delete? |
| --- | --- | --- |
| `build/` | Image build trees and outputs (`out/*.img`, `*.ext4`), staging, cache | `work/` and `cache/` yes. Keep verified `out/` images until copied and re-checked. |
| `firmware/` | Stock iPadOS 12.5.8 IPSW + `SHA256SUMS.ipsw` | No. Needed for rollback. |
| `logs/` | Per-run evidence under `logs/pipeline/<run-id>/` | Old runs yes; keep the last good run (`20261206-152540`) and the last failure. |
| `state/` | Checkpoint, host state, lock, history | No. It is the runtime source of truth. |
| `secrets/` | `password.txt`, `pin.txt` | Never commit or print. |
| `__pycache__/`, `*.pyc` | Python bytecode | Yes, always. |

## Tracked tree

```
docs/            README + AGENT-PROMPT handoff
  reference/     stable runbooks: DFU, boot chain, device, install, rollback, test, arch, storage
  plans/         short current plans
  history/       frozen old evidence; do not follow
  screenshots/   old display/touch evidence
pipeline/        run.sh (only entry) + stages/ + engine/ + lib.sh + stages.tsv
scripts/         active helpers: core/, image/, recovery/ + README
archive/         old tools and patches kept for reference only
lib/ debug/ tests/ patches/   shared libs, read-only checks, tests, active patch
ipad-config/     system/, desktop/, modules/, legacy/tablet/ + README
```

## When disk space is tight

1. Remove `__pycache__` directories outside `.git`.
2. Move old `logs/pipeline/<old-run-id>/` folders to external backup; keep the good run and last failure.
3. Delete `build/*/work` and `build/*/cache`; keep `out/` until the image is verified elsewhere.
4. Never force ignored paths into git. `git status --short` should not show `build/`, `firmware/`, `logs/`, `state/`, or `secrets/`.
