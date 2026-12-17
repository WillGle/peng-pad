#!/usr/bin/env bash
# STAGE 70-install — run the proven internal installer.
# Responsibility: verify the DFU/secrets/Orchard prerequisites, require
# ALLOW_INTERNAL=1 and a typed ERASE, then run scripts/core/ibss-install-pty.sh
# exactly once. No wipe, no boot, no retry.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=install

# Both doctor and the installer must use the binary that reached PWND.
# 0.3.20 (orchard-patched) never did on this iPad; the boot route uses the
# same 0.3.15 disklog. Keep them consistent or doctor rejects the 0.3.15 rule.
if [ -z "${ORCHARD_PATCHED:-}" ] && [ -x "$HOME/.local/bin/orchard-disklog" ]; then
  ORCHARD_PATCHED=$HOME/.local/bin/orchard-disklog
  export ORCHARD_PATCHED
fi

notify_section "stage 70-install"
notify_info "$SCOPE" "this stage writes internal storage; the iPadOS GPT must already be wiped"

require_allow_internal || exit 1
gate_require WIPE_OK "the install stage" || exit 1
gate_require POWEROFF_OK "the install stage" || exit 1
gate_require DFU2_OK "the install stage" || exit 1

if usb_has_product 1014; then
  notify_fail "$SCOPE" "05ac:1014 is present; the iPad is running Linux, not DFU"
  notify_action "$SCOPE" "power it off and re-run ./pipeline/run.sh install --from 60-dfu"
  exit 1
fi
count=$(usb_product_dirs 1227 | grep -c . || true)
if [ "$count" -ne 1 ]; then
  notify_fail "$SCOPE" "expected exactly one 05ac:1227, found $count"
  notify_action "$SCOPE" "re-run ./pipeline/run.sh install --from 60-dfu"
  exit 1
fi
node=$(usb_node_for "$(dfu_dir)")
if [ ! -w "$node" ]; then
  notify_fail "$SCOPE" "DFU node is not writable: $node"
  notify_action "$SCOPE" "inspect ./debug/udev.sh; do not start the installer yet"
  exit 1
fi

[ -r "$PASSWORD_FILE" ] || { notify_fail "$SCOPE" "missing $PASSWORD_FILE"; exit 1; }
[ -r "$PIN_FILE" ] || { notify_fail "$SCOPE" "missing $PIN_FILE"; exit 1; }
grep -qE '^[0-9]{6}$' "$PIN_FILE" ||
  { notify_fail "$SCOPE" "$PIN_FILE must contain exactly 6 digits"; exit 1; }
[ -x "$INSTALL_SCRIPT" ] || { notify_fail "$SCOPE" "installer is not executable: $INSTALL_SCRIPT"; exit 1; }
[ -x "$ORCHARD_STABLE" ] || { notify_fail "$SCOPE" "Orchard wrapper is not executable: $ORCHARD_STABLE"; exit 1; }
# The install route uses the normal patched Orchard, not the disk log binary
# that a previous `--mode disk` shell may have exported.
unset ORCHARD_PATCHED
command -v script >/dev/null 2>&1 ||
  { notify_fail "$SCOPE" "the PTY installer needs util-linux 'script'"; exit 1; }

if lock_file_held "$ROOT/state/ibss-install-pty.lock"; then
  notify_fail "$SCOPE" "another ibss-install-pty process holds the installer lock"
  notify_action "$SCOPE" "inspect ./debug/processes.sh; stop it only after checking what it is"
  exit 1
fi
running=$(pipeline_busy_processes 2>/dev/null || true)
if [ -n "$running" ]; then
  notify_fail "$SCOPE" "a competing installer/Orchard process is already running:"
  printf '%s\n' "$running" | sed 's/^/  /'
  notify_action "$SCOPE" "inspect ./debug/processes.sh; stop it only after checking what it is"
  exit 1
fi

notify_step "$SCOPE" "checking Orchard USB access (read-only doctor)"
doctor=$("$ORCHARD_STABLE" doctor 2>&1 || true)
if ! printf '%s\n' "$doctor" | grep -q 'USB access.*ready'; then
  notify_fail "$SCOPE" "Orchard USB access is not ready"
  printf '%s\n' "$doctor" | sed -n '1,12p' | sed 's/^/  /'
  notify_action "$SCOPE" "run ./debug/udev.sh and fix USB access before retrying"
  exit 1
fi
notify_ok "$SCOPE" "Orchard doctor reports USB access ready"

install_preflight "$SCOPE" || exit 1

notify_warn "$SCOPE" "the installer writes the internal disk and boots the new system"
notify_warn "$SCOPE" "rollback while Apple signs 12.5.8/16H88: ./scripts/recovery/idevicerestore-reset.sh"
confirm_erase "Install Omarchy on the iPad's internal storage?" || exit 1

# Mirror the proven boot order: apply the USB profile immediately before
# Orchard, then tell the installer not to run its own pkexec MFi cleanup.
notify_step "$SCOPE" "applying ${PROFILE:-baseline} USB profile before the installer"
host_apply_profile "${PROFILE:-baseline}" "$(dfu_dir)" || {
  notify_fail "$SCOPE" "could not apply the USB profile; installer not started"
  notify_action "$SCOPE" "inspect ./debug/host.sh and ./debug/udev.sh"
  exit 1
}

if patch_timing_is_auto; then
  notify_action "$SCOPE" "at PATCH: keep hands off the cable; Orchard resets USB and the port itself"
  notify_action "$SCOPE" "do NOT unplug: physical unplugs interrupt enumeration; wait for PWND or the tool's failure line"
else
  notify_action "$SCOPE" "at PATCH follow the manual replug countdown; HOLD Home while plugging back and keep holding Home ~5s; repeat once"
  notify_action "$SCOPE" "if it fails press Ctrl-C; never press Enter at a recovery prompt"
fi
notify_step "$SCOPE" "running the proven installer (ASSUME_YES=1; its own ERASE prompt is already satisfied)"
console="$PIPELINE_LOG_DIR/70-install-console-$(date +%H%M%S).log"
ptylog="$PIPELINE_LOG_DIR/70-install-pty-$(date +%H%M%S).log"
notify_info "$SCOPE" "installer TUI is isolated in: $console"
notify_info "$SCOPE" "this terminal shows only pipeline ACTION/INFO and PATCH guidance"

# The installer's Orchard TUI hides gaster's PATCH prompt behind a spinner.
# Watch the run log and surface the same ACTION guidance as stages 20/80.
watch_before=$(ls -1t "$ROOT"/logs/install-pty-*.log 2>/dev/null | head -1)
installer_watch_pid=""
PATCH_HELPER_PID_FILE="$PIPELINE_LOG_DIR/70-replug-helper.pid"
cleanup_installer_watch() {
  patch_stop_helper
  [ -n "$installer_watch_pid" ] && pipeline_kill_tree "$installer_watch_pid" 2>/dev/null || true
  pipeline_kill_children
}
trap cleanup_installer_watch EXIT INT TERM
(
  cpu_pin_self
  logfile=""
  for _ in $(seq 1 60); do
    newest=$(ls -1t "$ROOT"/logs/install-pty-*.log 2>/dev/null | head -1)
    if [ -n "$newest" ] && [ "$newest" != "$watch_before" ]; then
      logfile=$newest
      break
    fi
    sleep 1
  done
  [ -n "$logfile" ] || exit 0
  notify_info "$SCOPE" "watching installer log: $logfile"
  patch_watch_reset
  # Process substitution keeps the loop in this subshell; a pipe would create
  # another subshell that can survive and hold the pipeline lock.
  while IFS= read -r line; do
    case "$line" in
      *"Stage: PATCH"*)
        [ -w /dev/tty ] && printf '\a' >/dev/tty 2>/dev/null || true
        ;;
    esac
    patch_watch_line "$SCOPE" "$line"
  done < <(tail -n +1 -F "$logfile" 2>/dev/null 9>&-)
) 9>&- &
installer_watch_pid=$!

PIPELINE_PROFILE_PREPARED=1 ASSUME_YES=1 PTYLOG="$ptylog" "$INSTALL_SCRIPT" >"$console" 2>&1 9>&-
rc=$?
if [ "$rc" -ne 0 ]; then
  notify_fail "$SCOPE" "installer exited $rc; no retry was attempted"
  notify_info "$SCOPE" "installer log: $ROOT/logs/ibss-install-pty.log"
  notify_info "$SCOPE" "installer console: $console"
  notify_info "$SCOPE" "installer PTY log: $ptylog"
  notify_action "$SCOPE" "do not retry in place: power off, enter a cold DFU, then retry"
  notify_info "$SCOPE" "iPadOS may already be gone; rollback: ./scripts/recovery/idevicerestore-reset.sh"
  exit "$rc"
fi
notify_ok "$SCOPE" "installer returned success"

gate_set INSTALL_OK 1
notify_ok "$SCOPE" "INSTALL_OK=1; next stage boots the installed system"
