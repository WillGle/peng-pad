# Storage: what lives where and what never enters git

Measured 2026-12-16: `build/` 7.9 GB, `firmware/` 2.8 GB, `logs/` 39 MB, `state/` 52 KB, `secrets/` 12 KB. The repo itself (tracked files) is a few MB. Everything below is ignored by `.gitignore` and stays on disk only.

## Ignored roots (never commit)

| Path | What | Safe to delete? |
| --- | --- | --- |
| `build/` | Image build trees: `arch-distro/` 6.7 GB, `ipad-work/` 1.1 GB, `ipad-work-distro/` 120 MB, `minimal-linux/` < 1 MB. Outputs (`out/*.img`, `*.ext4`) plus `work/` and `cache/` staging. | `work/` and `cache/` yes (rebuildable). `out/` only after you copied the verified image elsewhere and re-checked `SHA256SUMS-v3`. |
| `firmware/` | Stock IPSW `iPad_64bit_12.5.8_16H88_Restore.ipsw` 2.8 GB + `SHA256SUMS.ipsw`. Needed for rollback. | No. Re-download is slow; keep one verified copy. |
| `logs/` | Per-run evidence under `logs/pipeline/<run-id>/`. Never trim a try before the next run ends. | Old runs yes, but keep at least the last good boot (`20261206-152540`) and the last failure. |
| `state/` | `pipeline-state.env` checkpoint, `pipeline-host.env`, lock, history. The single source of truth at runtime. | No. `--cleanup` repairs it; deleting it loses the checkpoint and gates. |
| `secrets/` | `password.txt`, `pin.txt`. | Never commit, never print. |
| `__pycache__/`, `*.pyc` | Regenerable bytecode, including `scripts/__pycache__`. | Yes, always. |

## Tracked tree (navigation)

```
docs/            README + AGENT-PROMPT handoff on top
  reference/     stable runbooks (DFU, boot chain, device, install, rollback, test, arch, storage)
  plans/         dated plans (exploit window, multi-scenario, custom install, follow-all)
  history/       frozen evidence, do not edit or follow
  screenshots/   old display/touch evidence
pipeline/        run.sh (only entry) + stages/ + engine/ + lib.sh + stages.tsv
scripts/         core/ image/ recovery/ hardware/ legacy/ + bin/orchard + README index
ipad-config/     system/ desktop/ modules/ legacy/tablet/ + README index
lib/ debug/ tests/ patches/   shared libs, read-only checks, offline tests, source patches
```

## Prune checklist (when disk is tight)

1. `find . -name __pycache__ -not -path './.git/*' -prune -exec rm -rf {} +` (bytecode only).
2. `du -sh build/*/logs pipeline` — move finished `logs/pipeline/<old-run-id>/` to external backup, keep last good + last failure.
3. `build/*/work build/*/cache` — delete only; `build/*/out` stays until the image is re-verified elsewhere.
4. Never `git add` an ignored path to force storage into git. Check with `git status --short` (must show no `build/`, `firmware/`, `logs/`, `state/`, `secrets/`).
