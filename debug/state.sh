#!/usr/bin/env bash
# DEBUG (read-only): the single pipeline checkpoint and gates.
# Takes no lock and writes no state.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "pipeline state"
debug_info "state file: $STATE_FILE"
debug_info "lock: $(debug_lock_state) ($LOCK_FILE)"
if [ -f "$STATE_FILE" ]; then
  debug_info "state mtime: $(date -Is -r "$STATE_FILE") size=$(stat -c %s "$STATE_FILE")"
  debug_checkpoint_summary
else
  debug_warn "no state file; no workflow has started"
fi

debug_section "run configuration"
if state_load; then
  for key in RUN_ID WORKFLOW MODE PROFILE IMAGE DFU_DIR DFU_SERIAL DFU_NODE; do
    value=$(state_get "$key")
    [ -n "$value" ] && printf '  %-12s %s\n' "$key:" "$value"
  done
  printf '  %-12s %s\n' "engine:" "$(debug_engine_state)"
else
  debug_warn "state file is empty or unreadable"
fi

debug_section "host changes (reversible)"
if host_load; then
  printf '  rule70=%s usbmuxd_stopped=%s\n' "$H_RULE_INSTALLED" "$H_USBMUXD_STOPPED"
  printf '  autoprobe_saved=%s mfi_block=%s mfi_was_loaded=%s mfi_unloaded=%s\n' \
    "${H_AUTOPROBE_SAVED:-none}" "$H_MFI_BLOCK" "$H_MFI_WAS_LOADED" "$H_MFI_UNLOADED"
  printf '  last_cleanup=%s updated=%s\n' "${H_LAST_CLEANUP:-none}" "${H_UPDATED:-unknown}"
else
  debug_info "no pipeline host changes recorded at $HOST_STATE_FILE"
fi

debug_section "recent history"
if [ -s "$HISTORY_FILE" ]; then
  tail -12 "$HISTORY_FILE" | sed 's/^/  /'
else
  debug_info "no history file yet"
fi
