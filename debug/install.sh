#!/usr/bin/env bash
# DEBUG (read-only): install sequence readiness, gates and the next safe action.
# Takes no pipeline lock, writes no state or logs, and never touches the iPad.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

bad=0
gate_is() { [ "$(state_get "$1")" = "1" ]; }
gate_value() { local v; v=$(state_get "$1"); printf '%s' "${v:-unset}"; }

IPSW=$ROOT/firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw
IPSW_BYTES=2963007018

debug_section "install checkpoint"
if [ -f "$STATE_FILE" ] && checkpoint_load; then
  printf '  workflow: %s\n' "${CP_WORKFLOW:-unknown}"
  printf '  stage:    %s (index %s) status=%s\n' "${CP_STAGE:-unknown}" "${CP_INDEX:-?}" "${CP_STATUS:-unknown}"
  printf '  mode:     %s  profile=%s\n' "${CP_MODE:-unknown}" "${CP_PROFILE:-unknown}"
  printf '  updated:  %s\n' "${CP_UPDATED:-unknown}"
  for gate in BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK INSTALL_OK INSTALLED_BOOT_OK VERIFY_OK; do
    printf '  %-18s %s\n' "$gate:" "$(gate_value "$gate")"
  done
  if [ "${CP_STATUS:-}" = "running" ] && ! pgrep -af '[p]ipeline/run\.sh' >/dev/null 2>&1; then
    debug_warn "checkpoint says running but no pipeline/run.sh process is alive; treat it as stale"
    debug_action "clean boot: ./pipeline/run.sh --new-run --mode disk --profile baseline"
  fi
else
  debug_warn "no checkpoint; boot the host-backed guest first"
  debug_action "next: ./pipeline/run.sh --new-run --mode disk --profile baseline"
  exit 0
fi

debug_section "gate order"
check_gate() {
  local key=$1 need=$2
  if gate_is "$key" && ! gate_is "$need"; then
    debug_fail "$key=1 but $need=1 is missing; checkpoint order is inconsistent"
    bad=1
  fi
}
check_gate WIPE_OK BOOT_OK
check_gate POWEROFF_OK WIPE_OK
check_gate DFU2_OK POWEROFF_OK
check_gate INSTALL_OK DFU2_OK
check_gate INSTALLED_BOOT_OK INSTALL_OK
check_gate VERIFY_OK INSTALLED_BOOT_OK
[ "$bad" -eq 0 ] && debug_ok "gates are in the expected order"

debug_section "destructive prerequisites"
if [ "${ALLOW_INTERNAL:-0}" = "1" ]; then
  debug_ok "ALLOW_INTERNAL=1 is set in this shell (40-wipe/70-install need it)"
else
  debug_info "ALLOW_INTERNAL is not set in this shell; set it for 40-wipe and 70-install"
fi
if [ -r "$PASSWORD_FILE" ]; then
  chars=$(tr -d '\n' <"$PASSWORD_FILE" | wc -c)
  if [ "$chars" -ge 8 ]; then
    debug_ok "guest password file is present and >= 8 characters"
  else
    debug_fail "guest password file is shorter than 8 characters"
    bad=1
  fi
else
  debug_fail "missing guest password file: $PASSWORD_FILE"
  bad=1
fi
if [ -r "$PIN_FILE" ] && grep -qE '^[0-9]{6}$' "$PIN_FILE"; then
  debug_ok "guest PIN file is exactly 6 digits"
else
  debug_fail "guest PIN file is missing or not exactly 6 digits: $PIN_FILE"
  bad=1
fi

debug_section "competing install work"
if lock_file_held "$ROOT/state/ibss-install-pty.lock"; then
  debug_warn "an installer holds state/ibss-install-pty.lock"
else
  debug_ok "installer lock is free"
fi
if pgrep -af '[i]bss-install' >/dev/null 2>&1; then
  debug_warn "an ibss-install process is running:"
  pgrep -af '[i]bss-install' | sed 's/^/  /'
fi
if [ -n "$(orchard_launchers)" ]; then
  debug_warn "an Orchard launcher is running:"
  orchard_launchers | sed 's/^/  /'
fi

debug_section "rollback readiness"
if [ -f "$IPSW" ]; then
  bytes=$(stat -c %s "$IPSW")
  if [ "$bytes" = "$IPSW_BYTES" ]; then
    debug_ok "IPSW present with the expected $IPSW_BYTES bytes"
  else
    debug_fail "IPSW size is $bytes, expected $IPSW_BYTES"
    bad=1
  fi
else
  debug_fail "missing IPSW: $IPSW"
  bad=1
fi
if command -v idevicerestore >/dev/null 2>&1 || command -v nix-shell >/dev/null 2>&1; then
  debug_ok "idevicerestore is reachable (directly or through nix-shell)"
else
  debug_fail "idevicerestore is not reachable; rollback is not ready"
  bad=1
fi
debug_info "rollback remains a separate destructive operation; see docs/reference/ROLLBACK-IPADOS.md"

debug_section "device and guest"
if usb_has_product 1014; then
  debug_ok "05ac:1014 Orchard Linux is present"
  if guest_alive; then
    src=$(guest_root_source)
    debug_info "guest root: ${src:-unknown}"
    case "$src" in
      /dev/nbd*) debug_ok "host-backed guest; 40-wipe may erase /dev/asp0n1" ;;
      /dev/asp0n1p2) debug_ok "internal installed system is running" ;;
      *) debug_warn "unexpected guest root: ${src:-unknown}" ;;
    esac
  else
    debug_warn "guest SSH is not reachable yet"
  fi
elif usb_has_product 1227; then
  debug_ok "05ac:1227 DFU is present; 60-dfu/70-install can use it"
elif usb_has_product 1281; then
  debug_warn "05ac:1281 Recovery; power off 10-15s and enter DFU from off"
elif usb_has_product 12ab || usb_has_product 12a8; then
  debug_fail "the iPad is in normal iOS (05ac:12ab/12a8), not DFU or Linux"
elif [ -n "$(usb_apple_devices)" ]; then
  debug_info "other Apple USB state:"
  debug_apple_table
else
  debug_info "no Apple USB device (iPad off or cable disconnected)"
fi

debug_section "next action"
if ! gate_is BOOT_OK; then
  debug_info "boot the host-backed guest first:"
  printf '  ./pipeline/run.sh --new-run --mode disk --profile baseline\n'
elif ! gate_is WIPE_OK; then
  if usb_has_product 1014 && guest_alive; then
    debug_action "wipe only /dev/asp0n1, then power off and enter the second DFU:"
    printf '  ALLOW_INTERNAL=1 ./pipeline/run.sh install --until 60-dfu\n'
    debug_info "checks: ./debug/state.sh ; ./debug/guest.sh ; ./debug/processes.sh"
  else
    debug_warn "wipe needs the host-backed guest running with 05ac:1014"
    debug_info "boot it first: ./pipeline/run.sh --from 10-dfu"
  fi
elif ! gate_is POWEROFF_OK; then
  debug_action "stop the guest and engine, then confirm 1014 is gone:"
  printf '  ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 50-poweroff\n'
  debug_info "checks: ./debug/processes.sh ; ./debug/gadget.sh"
elif ! gate_is DFU2_OK; then
  debug_action "enter DFU a second time, then record it:"
  printf '  ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 60-dfu\n'
  debug_info "checks: ./debug/dfu.sh ; ./debug/udev.sh"
elif ! gate_is INSTALL_OK; then
  debug_action "write Omarchy to internal storage from DFU:"
  printf '  ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 70-install\n'
  debug_info "checks: ./debug/processes.sh ; ./debug/logs.sh"
  debug_action "at PATCH: unplug/replug immediately, at least twice"
elif ! gate_is INSTALLED_BOOT_OK; then
  debug_action "boot the installed system (DFU or already-running Linux):"
  printf '  ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 80-boot-installed\n'
  debug_info "checks: ./debug/processes.sh ; ./debug/gadget.sh ; ./debug/net.sh"
  debug_info "at PATCH: unplug/replug immediately, at least twice"
elif ! gate_is VERIFY_OK; then
  debug_action "verify the internal system read-only:"
  printf '  ./pipeline/run.sh install --from 90-verify\n'
  debug_info "checks: ./debug/guest.sh"
else
  debug_ok "install workflow is complete (VERIFY_OK=1)"
fi

exit "$bad"
