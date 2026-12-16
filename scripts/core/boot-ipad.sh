#!/usr/bin/env bash
# Guarded entry point for the boot engine.
#
# Operators use ./pipeline/run.sh. Only pipeline stage 20-boot may call this
# wrapper, and it must pass PIPELINE_ENGINE_CALL=1 to prove that the parent
# pipeline run already holds state/pipeline.lock and owns the checkpoint.
#
# The wrapper does no work itself: it validates the guard and execs
# pipeline/engine/boot-engine.sh with the caller's environment.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
ENGINE="$ROOT/pipeline/engine/boot-engine.sh"

if [ "${PIPELINE_ENGINE_CALL:-0}" != "1" ] ||
   [ "${PIPELINE_LOCK_HELD:-0}" != "1" ] ||
   [ "${PIPELINE_STAGE_NAME:-}" != "20-boot" ]; then
  printf 'boot-ipad: internal engine wrapper, not an operator command\n' >&2
  printf 'boot-ipad: use ./pipeline/run.sh (boot) or ./pipeline/run.sh install\n' >&2
  printf 'boot-ipad: only pipeline stage 20-boot may start it, while holding the lock\n' >&2
  exit 2
fi

if [ ! -f "$ENGINE" ]; then
  printf 'boot-ipad: engine missing: %s\n' "$ENGINE" >&2
  exit 1
fi

exec bash "$ENGINE" "$@"
