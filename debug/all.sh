#!/usr/bin/env bash
# DEBUG (read-only): run every independent check in a useful order.
# Each child is read-only and may exit nonzero when its subject is absent;
# this wrapper only reports the combined result. It takes no lock.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

checks=(state install host udev usb dfu gadget net guest processes image logs preflight rollback)
failed=0
for check in "${checks[@]}"; do
  script="$HERE/$check.sh"
  [ -x "$script" ] || { printf 'MISSING debug script: %s\n' "$script" >&2; failed=$((failed + 1)); continue; }
  "$script" || failed=$((failed + 1))
done

printf '\n'
if [ "$failed" -eq 0 ]; then
  printf 'debug/all: every check passed\n'
else
  printf 'debug/all: %s check(s) reported a problem; see the section output above\n' "$failed"
  printf 'read-only next: ./debug/state.sh and ./debug/logs.sh\n'
fi
exit "$failed"
