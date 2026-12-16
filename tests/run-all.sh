#!/usr/bin/env bash
# One automated, non-hardware test chain.
#
#   ./tests/run-all.sh          # syntax + offline suite + full install preflight
#   ./tests/run-all.sh --quick  # same, skip the 2.8 GB IPSW SHA-256
#
# Only scripts/install/preflight-install.sh performs network/rollback checks;
# the iPad is never touched. Exit 0 only when every step passes.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
. "$ROOT/lib/notify.sh"

QUICK=0
for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

rc=0

notify_section "automated test chain"
notify_info test "repo: $ROOT"
notify_info test "mode: $([ "$QUICK" = 1 ] && echo quick || echo full)"

notify_section "1/3 syntax"
syntax_fail=0
while IFS= read -r -d '' f; do
  if ! bash -n "$f" 2>/dev/null; then
    notify_fail test "syntax: $f"
    syntax_fail=1
  fi
done < <(find "$ROOT/pipeline" "$ROOT/lib" "$ROOT/debug" "$ROOT/scripts" \
  "$ROOT/tests" -name '*.sh' -print0)
if [ "$syntax_fail" -eq 0 ]; then
  notify_ok test "all shell files pass bash -n"
else
  rc=1
fi

notify_section "2/3 offline pipeline suite"
if "$ROOT/tests/test_pipeline.sh"; then
  notify_ok test "offline pipeline suite passed"
else
  notify_fail test "offline pipeline suite failed"
  rc=1
fi

notify_section "3/3 install preflight"
args=(--allow-no-device)
[ "$QUICK" = 1 ] && args+=(--skip-ipsw-hash)
if "$ROOT/scripts/core/preflight-install.sh" "${args[@]}"; then
  notify_ok test "install preflight passed"
else
  notify_fail test "install preflight failed"
  rc=1
fi

notify_section "summary"
if [ "$rc" -eq 0 ]; then
  notify_ok test "AUTOMATED TEST CHAIN PASSED"
else
  notify_fail test "AUTOMATED TEST CHAIN FAILED (see the sections above)"
fi
exit "$rc"
