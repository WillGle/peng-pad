#!/usr/bin/env bash
# Read-only debug helpers. Source this file; never execute it.
#
# Rules for every debug script:
#   - no pipeline lock
#   - no writes to state/, logs/ or the device
#   - sysfs only; never hardcode a USB bus path such as 1-1
#   - report udev rules from both /run/udev and /etc/udev
#
# pipeline/lib.sh is safe to source: it only defines variables/functions and
# reads the stage manifest. It does not create directories or take the lock.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
# shellcheck source=../pipeline/lib.sh
. "$ROOT/pipeline/lib.sh"

debug_section() { notify_section "$*"; }
debug_info() { notify_info debug "$*"; }
debug_action() { notify_action debug "$*"; }
debug_ok() { notify_ok debug "$*"; }
debug_warn() { notify_warn debug "$*"; }
debug_fail() { notify_fail debug "$*"; }

# debug_lock_state : FREE or HELD, without taking the lock.
debug_lock_state() {
  if [ ! -e "$LOCK_FILE" ]; then
    printf 'FREE (no file)'
    return 0
  fi
  if flock -n "$LOCK_FILE" true 2>/dev/null; then
    printf 'FREE'
  else
    printf 'HELD'
  fi
}

# debug_engine_state : human summary from the checkpoint only.
debug_engine_state() {
  if engine_is_ours; then
    printf 'alive pid=%s log=%s' "$(state_get ENGINE_PID)" "$(state_get ENGINE_LOG)"
    return 0
  fi
  if [ -n "$(state_get ENGINE_PID)" ]; then
    printf 'stale pid=%s (process gone or pid reused)' "$(state_get ENGINE_PID)"
    return 0
  fi
  printf 'none recorded'
}

# debug_rule_presence <basename> : print both locations, never edit.
debug_rule_presence() {
  local name=$1 dir found=0
  for dir in "${UDEV_RULE_DIRS[@]}"; do
    if [ -e "$dir/$name" ]; then
      printf '  present: %s\n' "$dir/$name"
      found=1
    else
      printf '  absent:  %s\n' "$dir/$name"
    fi
  done
  [ "$found" -eq 1 ]
}

# debug_apple_table : one line per 05ac device using sysfs.
debug_apple_table() {
  local d p
  while read -r d p; do
    printf '  %-8s 05ac:%-4s %-45s driver=%s node=%s\n' \
      "$(basename "$d")" "$p" "$(usb_mode_name "$p")" \
      "$(usb_driver_for "$d")" "$(usb_node_for "$d")"
  done < <(usb_apple_devices)
}

debug_checkpoint_summary() {
  if checkpoint_load; then
    printf '  stage:    %s (index %s) status=%s\n' "$CP_STAGE" "$CP_INDEX" "$CP_STATUS"
    printf '  workflow: %s  mode=%s profile=%s\n' "${CP_WORKFLOW:-?}" "${CP_MODE:-?}" "${CP_PROFILE:-?}"
    printf '  image:    %s\n' "${CP_IMAGE:-none}"
    printf '  updated:  %s\n' "${CP_UPDATED:-unknown}"
    printf '  note:     %s\n' "${CP_NOTE:-none}"
    printf '  log:      %s\n' "${CP_LOG:-none}"
    printf '  gates:   '
    local gate any=0
    for gate in BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK INSTALL_OK INSTALLED_BOOT_OK VERIFY_OK; do
      if [ "$(state_get "$gate")" = "1" ]; then
        printf ' %s' "$gate"
        any=1
      fi
    done
    [ "$any" -eq 1 ] || printf ' none'
    printf '\n'
  else
    printf '  no checkpoint at %s\n' "$STATE_FILE"
  fi
}
