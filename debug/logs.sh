#!/usr/bin/env bash
# DEBUG (read-only): where are the logs, and what do the newest ones say?
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "logs"
debug_info "pipeline log root: $PIPELINE_LOG_ROOT"
if [ -d "$PIPELINE_LOG_ROOT" ]; then
  find "$PIPELINE_LOG_ROOT" -maxdepth 2 -type f -printf '%TY-%Tm-%Td %TH:%TM  %10s  %p\n' 2>/dev/null |
    sort -r | sed -n '1,20p' | sed 's/^/  /'
else
  debug_info "no pipeline log directory yet"
fi

if state_load; then
  engine_log=$(state_get ENGINE_LOG)
  if [ -n "$engine_log" ] && [ -f "$engine_log" ]; then
    echo
    debug_info "tail of engine output $engine_log:"
    tail -20 "$engine_log" | sed 's/^/  /'
  fi
  cp_log=$(state_get LOG)
  if [ -n "$cp_log" ] && [ -f "$cp_log" ]; then
    echo
    debug_info "tail of checkpoint stage log $cp_log:"
    tail -30 "$cp_log" | sed 's/^/  /'
  fi
fi

echo
for f in "$LOG_DIR/ibss-install-pty.log" "$LOG_DIR/install-pty.log"; do
  if [ -f "$f" ]; then
    debug_info "tail of $f:"
    tail -20 "$f" | sed 's/^/  /'
  fi
done
