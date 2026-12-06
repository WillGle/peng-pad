#!/usr/bin/env bash
# DEBUG (read-only): pipeline lock, owned engine and competing processes.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "lock and engine"
debug_info "pipeline lock: $(debug_lock_state) ($LOCK_FILE)"
debug_info "engine: $(debug_engine_state)"
if engine_is_ours; then
  pid=$(state_get ENGINE_PID)
  ps -o pid=,ppid=,pgid=,etime=,args= -p "$pid" 2>/dev/null | sed 's/^/  /' || true
fi

debug_section "installer lock"
if lock_file_held "$ROOT/state/ibss-install-pty.lock"; then
  debug_warn "another ibss-install-pty process holds its own lock"
else
  debug_ok "installer lock is free"
fi

debug_section "competing processes"
busy=$(pipeline_busy_processes)
if [ -n "$busy" ]; then
  printf '%s\n' "$busy" | sed 's/^/  /'
else
  debug_ok "no Orchard launcher/installer/restore/engine process"
fi

echo
for pat in '[g]aster' 'checkra1n-53154d87594cf67c[.]real' '[o]rchard.*install'; do
  found=$(pgrep -af "$pat" 2>/dev/null || true)
  if [ -n "$found" ]; then
    debug_warn "pattern $pat:"
    printf '%s\n' "$found" | sed 's/^/  /'
  fi
done

echo
if command -v tmux >/dev/null 2>&1; then
  sessions=$(tmux list-sessions 2>/dev/null || true)
  if [ -n "$sessions" ]; then
    debug_info "tmux sessions:"
    printf '%s\n' "$sessions" | sed 's/^/  /'
  else
    debug_info "no tmux sessions"
  fi
fi
