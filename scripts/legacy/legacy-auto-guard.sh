#!/usr/bin/env bash
# Shared guard for the legacy automatic launchers.
#
# Supported entry points:
#   ./pipeline/run.sh ...          boot chain (one operator, one launcher, one lock)
#   ./pipeline/run.sh install ...  gated internal install (same lock/checkpoint)
#   ./debug/*.sh                   read-only diagnostics
#
# The scripts that used to wait for DFU and start a launcher or installer by
# themselves are kept for history, but they must not run next to the pipeline:
# two waiters can start two launchers, and a stale one can act on a device the
# operator did not select.
#
# Usage, immediately after ROOT is set and before any state/log/lock file is
# created:
#
#   # shellcheck source=legacy-auto-guard.sh
#   . "$ROOT/scripts/legacy/legacy-auto-guard.sh"
#   legacy_auto_guard "$(basename "$0")" || exit $?
#
# For a deliberate legacy run only:
#   ALLOW_LEGACY_AUTO=1 ./scripts/<name>.sh
#
# Source this file; do not execute it.

legacy_auto_guard() {
  local name=${1:-legacy script}
  [ "${ALLOW_LEGACY_AUTO:-0}" = 1 ] && return 0
  cat >&2 <<EOF
$name is a legacy automatic launcher and is disabled.

It can race the supported chains, so it does not start by itself. Use:
  ./pipeline/run.sh --new-run [--mode reference|disk] [--profile baseline|minimal]
  ALLOW_INTERNAL=1 ./pipeline/run.sh install     (gated internal install)
  ./debug/all.sh                                (read-only diagnostics)

For a deliberate legacy run only:
  ALLOW_LEGACY_AUTO=1 $name
EOF
  return 2
}
