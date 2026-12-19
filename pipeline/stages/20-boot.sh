#!/usr/bin/env bash
# STAGE 20-boot — start the single boot engine and wait for 05ac:1014.
# Responsibility: exactly one detached engine launch through the guarded
# scripts/core/boot-ipad.sh wrapper, then wait for the m1n1/Orchard Linux gadget.
# No wipe, no install, no second engine, no retry.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=boot
notify_section "stage 20-boot"
notify_info "$SCOPE" "mode=$MODE profile=$PROFILE image=${IMAGE:-none}"

# One engine, one device.
if engine_is_ours; then
  notify_fail "$SCOPE" "a pipeline boot engine is already alive (pid=$(state_get ENGINE_PID))"
  notify_action "$SCOPE" "inspect ./debug/processes.sh, then stop it with ./pipeline/run.sh --cleanup"
  exit 1
fi
if [ -n "$(orchard_launchers)" ]; then
  notify_fail "$SCOPE" "an Orchard launcher is already running; refusing a second launch"
  orchard_launchers | sed 's/^/  /'
  exit 1
fi
if usb_has_product 1014; then
  notify_fail "$SCOPE" "05ac:1014 is already present; a Linux session is already running"
  notify_action "$SCOPE" "attach/inspect with ./debug/guest.sh, or power-cycle and re-enter DFU"
  exit 1
fi
dir=$(dfu_state_dir) || {
  notify_fail "$SCOPE" "no recorded DFU device; run stage 10-dfu first"
  exit 1
}
count=$(usb_product_dirs 1227 | grep -c . || true)
if [ "$count" -ne 1 ]; then
  notify_fail "$SCOPE" "expected exactly one 05ac:1227, found $count"
  notify_action "$SCOPE" "re-run ./pipeline/run.sh --from 10-dfu"
  exit 1
fi
notify_ok "$SCOPE" "DFU ready: $dir serial=$(cat "$dir/serial" 2>/dev/null || echo unknown)"
host_old_scheme_enable "$dir" || exit 1

# Record the current drivers_autoprobe in the reversible host state before the
# engine changes it. If the engine is killed with SIGKILL, --cleanup can still
# restore the original value.
current_autoprobe=$(host_autoprobe_read)
case "$current_autoprobe" in
  0|1)
    host_load || true
    if [ -z "${H_AUTOPROBE_SAVED:-}" ]; then
      host_set AUTOPROBE_SAVED "$current_autoprobe" &&
        notify_info "$SCOPE" "recorded drivers_autoprobe=$current_autoprobe for cleanup"
    fi
    ;;
  *)
    notify_warn "$SCOPE" "drivers_autoprobe is not readable ($current_autoprobe); not recording it"
    ;;
esac
if host_mfi_loaded; then
  host_load || true
  if [ "${H_MFI_WAS_LOADED:-0}" != "1" ]; then
    host_set MFI_WAS_LOADED 1 &&
      notify_info "$SCOPE" "recorded loaded apple_mfi_fastcharge for cleanup"
  fi
fi

# Host preparation can run here; it is normally a no-op after stage 10. The
# USB profile itself is applied later, when the engine has finished preflight
# and is waiting to launch. That keeps the proven "profile immediately before
# Orchard" timing while letting this stage keep the terminal for sudo.
host_dfu_prepare || exit 1

# Start the engine in its own session. The wrapper requires the guard; the
# engine closes fd 9 so the pipeline lock is not inherited, and writes its
# exit status to STATUS_FILE for this stage.
pidfile="$PIPELINE_LOG_DIR/20-boot-engine.pid"
statusfile="$PIPELINE_LOG_DIR/20-boot-engine.status"
outfile="$PIPELINE_LOG_DIR/20-boot-engine.out"
profile_request="$PIPELINE_LOG_DIR/20-profile-request"
profile_ack="$PIPELINE_LOG_DIR/20-profile-ack"
rm -f "$pidfile" "$statusfile" "$profile_request" "$profile_ack"
: >"$outfile"
command -v setsid >/dev/null 2>&1 || {
  notify_fail "$SCOPE" "setsid is required to detach the boot engine"
  exit 1
}

notify_step "$SCOPE" "starting scripts/core/boot-ipad.sh once (guarded wrapper -> engine)"
PIPELINE_ENGINE_CALL=1 \
PIPELINE_ENGINE_STATUS_FILE="$statusfile" \
PIPELINE_PROFILE_DEFERRED=1 \
PIPELINE_PROFILE_REQUEST="$profile_request" \
PIPELINE_PROFILE_ACK="$profile_ack" \
PIPELINE_PROFILE_PARENT_PID=$$ \
WAIT_SECONDS="${ENGINE_DFU_WAIT:-60}" \
  setsid bash -c 'exec 9>&- 2>/dev/null || true; printf "%s\n" "$$" >"$1"; shift; exec "$@"' \
    _ "$pidfile" "$ENGINE_WRAPPER" >"$outfile" 2>&1 &
launcher=$!

# The engine inherited the full CPU affinity mask when forked above. Pin only
# this stage's own profile/wait polling to the housekeeping core so it cannot
# preempt gaster on its --busy-cpu core.
cpu_pin_self

for _ in $(seq 1 50); do
  [ -s "$pidfile" ] && break
  sleep 0.1
done
if [ ! -s "$pidfile" ]; then
  notify_fail "$SCOPE" "the engine did not publish its pid; tail $outfile"
  tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
  exit 1
fi
pid=$(cat "$pidfile")
case "$pid" in
  ''|*[!0-9]*)
    notify_fail "$SCOPE" "invalid engine pid '$pid'"
    exit 1
    ;;
esac
if ! kill -0 "$pid" 2>/dev/null; then
  rc=$(cat "$statusfile" 2>/dev/null || echo unknown)
  notify_fail "$SCOPE" "engine pid $pid exited immediately (rc=$rc)"
  tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
  exit 1
fi

engine_record "$pid" "$outfile"
notify_info "$SCOPE" "engine pid=$pid output=$outfile"

# Follow the engine log on the operator's terminal. The tail writes to
# /dev/tty, not to this script's stdout, so it cannot keep run_stage's pipe
# open after stage 20 exits. If there is no terminal, the file log is the
# source of truth.
tty_tail_pid=""
if [ -r /dev/tty ] && [ -w /dev/tty ]; then
  # 9>&- : never let the tail inherit the pipeline lock fd; a surviving tail
  # would hold the lock and block the next run (stage 80 already does this).
  cpu_housekeeping tail -n +1 -F "$outfile" >/dev/tty 2>&1 9>&- &
  tty_tail_pid=$!
  # Kill the tty tail and any other stage children on every exit path: the
  # tail otherwise survives a failed stage, keeps the pipeline lock fd, and
  # blocks the next run (seen 2026-12-18 twice).
  trap 'kill "$tty_tail_pid" 2>/dev/null || true; pipeline_kill_children' EXIT INT TERM
fi

# The engine runs preflight with no root, then asks this stage to apply the USB
# profile. This keeps the proven order "preflight -> profile -> launch" while
# this stage still has the operator's terminal for sudo.
profile_wait=${PROFILE_WAIT_SECONDS:-180}
profile_deadline=$((SECONDS + profile_wait))
notify_info "$SCOPE" "waiting for the engine's profile request (up to ${profile_wait}s)"
while :; do
  if [ -s "$profile_request" ]; then
    request_dir=$(head -n 1 "$profile_request")
    [ -n "$request_dir" ] || request_dir=$dir
    # Ask for the operator's readiness BEFORE changing the USB profile.
    # Waiting after the profile leaves the DFU device unprofiled/idle and was
    # a source of missed exploit windows.
    if [ -t 0 ] && [ "${PIPELINE_ASSUME_YES:-0}" != "1" ]; then
      notify_action "$SCOPE" "hand on the cable; be ready at PATCH (~10 s after launch)"
      if patch_timing_is_auto; then
        notify_action "$SCOPE" "at PATCH keep hands off: Orchard resets USB and the port itself; do not unplug"
      else
        notify_action "$SCOPE" "at PATCH follow the countdown: UNPLUG, plug back, then repeat once; never press Enter at a recovery prompt"
      fi
      printf 'Press Enter when ready: '
      read -r _ || true
    fi
    notify_step "$SCOPE" "applying $PROFILE profile while the engine waits"
    if ! host_apply_profile "$PROFILE" "$request_dir"; then
      notify_fail "$SCOPE" "USB profile failed; stopping the waiting engine"
      engine_stop
      exit 1
    fi
    host_old_scheme_enable "$request_dir" || { engine_stop; exit 1; }
    printf 'ok\n' >"$profile_ack"
    notify_ok "$SCOPE" "profile applied; engine is launching Orchard now"
    break
  fi
  if ! kill -0 "$pid" 2>/dev/null; then
    rc=$(cat "$statusfile" 2>/dev/null || echo unknown)
    notify_fail "$SCOPE" "engine pid $pid exited before requesting the profile (rc=$rc)"
    tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
    exit 1
  fi
  if [ "$SECONDS" -ge "$profile_deadline" ]; then
    notify_fail "$SCOPE" "engine did not request the profile within ${profile_wait}s"
    engine_stop
    exit 1
  fi
  sleep 0.2
done

notify_info "$SCOPE" "waiting for the configured 05ac:1014 gadget (up to ${BOOT_WAIT_SECONDS:-900}s)"
if patch_timing_is_auto; then
  notify_action "$SCOPE" "keep hands off the cable: at PATCH Orchard resets USB and the port itself"
else
  notify_action "$SCOPE" "keep the cable ready: at PATCH follow the replug countdown; never press Enter at a recovery prompt"
fi

if ! wait_single_product 1014 "${BOOT_WAIT_SECONDS:-900}" "$SCOPE" "$pid" "$outfile" "$statusfile"; then
  if engine_is_ours; then
    notify_warn "$SCOPE" "stopping the failed engine; logs and checkpoint are kept"
    engine_stop
  fi
  # The engine's last lines carry the exploit state and the CLI's replug
  # timing; show them here so the operator does not have to open the file.
  if [ -s "$outfile" ]; then
    notify_info "$SCOPE" "last engine lines:"
    tail -15 "$outfile" 2>/dev/null | sed 's/^/  /'
  fi
  exit 1
fi

if ! kill -0 "$pid" 2>/dev/null; then
  rc=$(cat "$statusfile" 2>/dev/null || echo unknown)
  if [ "$rc" != "0" ]; then
    notify_fail "$SCOPE" "engine exited rc=$rc after the gadget appeared; the disk is not being served"
    tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
    exit 1
  fi
  notify_warn "$SCOPE" "engine exited 0 after handoff; if SSH never comes, use ./pipeline/run.sh --from 20-boot"
fi

notify_ok "$SCOPE" "05ac:1014 is present; 30-guest-verify configures NCM and waits for SSH"
