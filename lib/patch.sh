#!/usr/bin/env bash
# State-driven PATCH/replug guidance for the boot engine and the install stages.
#
# The USB bus is authoritative, never a countdown:
#   - after PATCH, the default is the proven manual 0/1/6/7 s replug
#     countdown: unplug, plug back while holding Home and keep holding Home
#     ~5 s, then repeat once; after that stay connected for PWND/iBSS;
#   - manual mode disables Orchard's 10 s USB port-reset watcher in
#     scripts/core/orchard-stable.sh so the two do not fight over the port;
#   - PATCH_TIMING=auto opts into Orchard's hands-off reset and port-reset
#     sequence instead;
#   - after pwned DFU/iBSS starts, USB drops are normal and must not prompt;
#   - a recovery prompt after a failure must not be auto-answered.
#
# The manual countdown runs in a detached helper with absolute millisecond
# deadlines so the log reader never sleeps; PWND/iBSS/failure lines are still
# handled immediately, and state lines are suppressed while the countdown is
# active so they cannot contradict its physical actions. The helper is pinned
# to the pipeline housekeeping CPU so it cannot preempt gaster on its own core.
#
# Usage:
#   patch_watch_reset
#   tail -F "$log" | while IFS= read -r line; do
#     patch_watch_line "$SCOPE" "$line"
#   done
#   patch_stop_helper        # on cleanup
#
# Source lib/notify.sh and lib/usb.sh first.

_patch_lib_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=cpu.sh
. "$_patch_lib_dir/cpu.sh"
unset _patch_lib_dir

PATCH_TIMING_DEFAULT="0 1 6 7"
PATCH_HELPER_PID_FILE=${PATCH_HELPER_PID_FILE:-${TMPDIR:-/tmp}/peng-pad-replug-${BASHPID:-$$}.pid}

patch_stop_helper() {
  local pf=${PATCH_HELPER_PID_FILE:-} pid child
  [ -n "$pf" ] && [ -s "$pf" ] || return 0
  pid=$(cat "$pf" 2>/dev/null || true)
  rm -f "$pf"
  case "$pid" in ''|*[!0-9]*) return 0 ;; esac
  for child in $(pgrep -P "$pid" 2>/dev/null); do
    kill "$child" 2>/dev/null || true
  done
  kill "$pid" 2>/dev/null || true
  return 0
}

patch_watch_reset() {
  patch_stop_helper
  PATCH_SEEN=0
  PATCH_PWNED=0
  PATCH_IBSS=0
  PATCH_REPLUG_PROMPTED=0
  PATCH_COUNTDOWN=0
  PATCH_COUNTDOWN_UNTIL_MS=0
  PATCH_DFU_PLAIN_NOTED=0
  PATCH_FAILED=0
}

patch_timing_value() {
  printf '%s\n' "${PATCH_TIMING:-$PATCH_TIMING_DEFAULT}"
}

patch_timing_is_auto() {
  [ "${PATCH_TIMING:-$PATCH_TIMING_DEFAULT}" = auto ]
}

# True only while a manual countdown is running. State lines from Orchard are
# stale or contradictory during that window; the helper reports state after it.
_patch_countdown_active() {
  [ "${PATCH_COUNTDOWN:-0}" = 1 ] || return 1
  local until_ms=${PATCH_COUNTDOWN_UNTIL_MS:-0} now
  [ "$until_ms" -gt 0 ] || return 1
  now=$(_patch_now_ms)
  [ "$now" -lt "$until_ms" ]
}

_patch_now_ms() {
  local ms
  ms=$(date +%s%3N 2>/dev/null || true)
  case "$ms" in
    ''|*[!0-9]*) printf '%s000\n' "$(date +%s)" ;;
    *) printf '%s\n' "$ms" ;;
  esac
}

# Sleep until an absolute epoch-millisecond deadline without accumulating
# per-step drift from notify output or shell overhead.
_patch_sleep_until_ms() {
  local target=$1 rem
  while :; do
    rem=$(( target - $(_patch_now_ms) ))
    [ "$rem" -le 0 ] && return 0
    if [ "$rem" -ge 150 ]; then
      sleep 0.05
    elif [ "$rem" -ge 30 ]; then
      sleep 0.01
    else
      sleep 0.005 2>/dev/null || sleep 0.01
    fi
  done
}

_patch_helper_main() {
  local scope=$1
  local -a t=($(patch_timing_value))
  local start=${PATCH_START_DELAY:-0}
  local last=${t[${#t[@]}-1]}
  local end=$((last + 3))
  local base_ms deadline grace grace_end
  local bell=/dev/null state saw_plain=0 saw_recovery=0 saw_1014=0
  local idx=0 off

  if ( exec 3>/dev/tty ) 2>/dev/null; then bell=/dev/tty; fi
  exec 3>&- 2>/dev/null || true
  base_ms=$(_patch_now_ms)

  for off in "${t[@]}"; do
    idx=$((idx + 1))
    deadline=$(( base_ms + (start + off) * 1000 ))
    _patch_sleep_until_ms "$deadline"
    printf '\a' >"$bell" 2>/dev/null || true
    case "$idx" in
      1) notify_action "$scope" "[${off}s] UNPLUG NOW; press and HOLD Home" ;;
      2) notify_action "$scope" "[${off}s] PLUG BACK NOW while holding Home; keep holding Home ~5s" ;;
      3) notify_action "$scope" "[${off}s] UNPLUG AGAIN NOW; press and HOLD Home" ;;
      4) notify_action "$scope" "[${off}s] PLUG BACK NOW while holding Home; keep holding Home ~5s, then hands off" ;;
      *) notify_action "$scope" "[${off}s] NOW: step $idx" ;;
    esac
    if [ "$idx" -eq 2 ] && [ "${#t[@]}" -ge 3 ]; then
      notify_info "$scope" "next unplug at [${t[2]}s]"
    fi
  done

  deadline=$(( base_ms + (start + end) * 1000 ))
  _patch_sleep_until_ms "$deadline"
  notify_info "$scope" "[${end}s] DONE: do not touch the cable; PWND should follow within 120 s"

  # gaster keeps trying for 120 s and Orchard retries by itself when the
  # device returns. Poll sysfs here, off the log-reader thread, until PWND,
  # the Linux gadget, or the grace window ends.
  grace=${PATCH_POST_WAIT:-150}
  grace_end=$(( deadline + grace * 1000 ))
  while :; do
    if usb_has_product 1227; then
      state=plain
      declare -F usb_pwnd_state >/dev/null && state=$(usb_pwnd_state)
      if [ "$state" = pwned ]; then
        notify_ok "$scope" "pwned DFU reached (PWND); stay connected"
        return 0
      fi
      if [ "$saw_plain" -eq 0 ]; then
        saw_plain=1
        notify_info "$scope" "device is back in DFU without PWND yet; stay connected, do not replug"
      fi
    elif usb_has_product 1014; then
      if [ "$saw_1014" -eq 0 ]; then
        saw_1014=1
        notify_info "$scope" "Orchard Linux gadget is up; stay connected"
      fi
      return 0
    elif usb_has_product 1281; then
      if [ "$saw_recovery" -eq 0 ]; then
        saw_recovery=1
        notify_info "$scope" "Recovery 05ac:1281 after countdown; do not replug"
      fi
    fi
    [ "$(_patch_now_ms)" -ge "$grace_end" ] && break
    sleep 0.5
  done
  notify_fail "$scope" "gaster/Orchard did not reach PWND within ${grace}s"
  notify_action "$scope" "press Ctrl-C; power off 10-15 s, enter a cold DFU, then retry"
  return 0
}

_patch_start_helper() {
  local scope=$1 pf=${PATCH_HELPER_PID_FILE:-} pid
  patch_stop_helper
  [ -n "$pf" ] || return 0
  (
    trap 'if [ -n "${PATCH_HELPER_PID_FILE:-}" ] &&
             [ "$(cat "$PATCH_HELPER_PID_FILE" 2>/dev/null || true)" = "$BASHPID" ]; then
            rm -f "$PATCH_HELPER_PID_FILE"
          fi' EXIT
    cpu_pin_self
    _patch_helper_main "$scope"
  ) </dev/null &
  pid=$!
  printf '%s\n' "$pid" >"$pf" 2>/dev/null || true
}

patch_watch_line() {
  local scope=$1 line=$2

  case "$line" in
    *"Stage: PATCH"*)
      patch_stop_helper
      PATCH_SEEN=1
      PATCH_PWNED=0
      PATCH_IBSS=0
      PATCH_REPLUG_PROMPTED=0
      PATCH_COUNTDOWN=0
      PATCH_COUNTDOWN_UNTIL_MS=0
      PATCH_DFU_PLAIN_NOTED=0
      PATCH_FAILED=0
      notify_step "$scope" "Stage: PATCH reached; gaster is working"
      if patch_timing_is_auto; then
        notify_info "$scope" "hands-off Orchard sequence: keep hands off the cable; gaster resets USB and Orchard resets the port after ~10 s if needed"
      else
        notify_info "$scope" "manual replug countdown: hold the cable; [0s] unplug, [1s] plug back while holding Home ~5s, [6s] unplug, [7s] plug back while holding Home ~5s"
      fi
      ;;

    *"Unplug and replug the device now"*)
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_COUNTDOWN" = 0 ] && [ "$PATCH_FAILED" = 0 ]; then
        if patch_timing_is_auto; then
          # gaster's upstream line is handled by Orchard's own gaster loop and
          # port-reset watcher; a physical unplug interrupts enumeration.
          notify_info "$scope" "hands off: Orchard resets the device itself; do NOT unplug the cable"
          return 0
        fi
        PATCH_COUNTDOWN=1
        local -a t=($(patch_timing_value))
        local last=${t[${#t[@]}-1]}
        PATCH_COUNTDOWN_UNTIL_MS=$(( $(_patch_now_ms) + (last + 3) * 1000 ))
        notify_warn "$scope" "countdown starts now; get the cable and hold Home when plugging back"
        _patch_start_helper "$scope"
      fi
      ;;

    *"Now you can boot untrusted images."*)
      if [ "$PATCH_PWNED" = 0 ]; then
        PATCH_PWNED=1
        patch_stop_helper
        notify_ok "$scope" "pwned DFU reached; no replug is needed"
      fi
      ;;

    *"Sending the patched iBSS"*|*"Waiting for the iBSS"*|*"Sending the patched iBEC"*|*"iBSS is loading"*|*"Starting m1n1"*)
      if [ "$PATCH_IBSS" = 0 ]; then
        PATCH_IBSS=1
        patch_stop_helper
        notify_ok "$scope" "iBSS/m1n1 upload started; USB drops are expected, do not replug"
      fi
      ;;

    *"USB port reset: not needed, the device came back by itself"*)
      _patch_countdown_active && return 0
      notify_info "$scope" "device self-recovered; leave the cable connected"
      ;;

    *"USB port reset: the device dropped after the exploit"*)
      _patch_countdown_active && return 0
      if patch_timing_is_auto; then
        notify_info "$scope" "Orchard sequence: waiting 10 s for the device, then it resets the USB port; keep hands off"
      fi
      ;;

    *"USB port reset "[0-9]*)
      _patch_countdown_active && return 0
      if patch_timing_is_auto; then
        notify_info "$scope" "Orchard is resetting the USB port; keep hands off the cable"
      fi
      ;;

    *"USB now: no Apple device"*)
      # Non-blocking: the helper owns post-PATCH waiting only in manual mode.
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_PWNED" = 0 ] &&
         [ "$PATCH_IBSS" = 0 ] && [ "$PATCH_FAILED" = 0 ]; then
        if patch_timing_is_auto; then
          if [ "$PATCH_REPLUG_PROMPTED" = 0 ]; then
            PATCH_REPLUG_PROMPTED=1
            notify_info "$scope" "device dropped after PATCH; keep hands off: Orchard resets the USB port after ~10 s if it does not return"
          fi
          return 0
        fi
        _patch_countdown_active && return 0
        if [ "$PATCH_COUNTDOWN" = 1 ]; then
          # The countdown helper owns post-countdown state reporting.
          return 0
        fi
        if [ "$PATCH_REPLUG_PROMPTED" = 0 ]; then
          local state=plain
          if usb_has_product 1227; then
            declare -F usb_pwnd_state >/dev/null && state=$(usb_pwnd_state)
            if [ "$state" = pwned ]; then
              PATCH_PWNED=1
              notify_ok "$scope" "pwned DFU reached (PWND); stay connected"
            else
              notify_info "$scope" "device returned by itself (DFU without PWND); gaster is still working, do not replug"
            fi
          elif usb_has_product 1281; then
            notify_info "$scope" "device is in Recovery 05ac:1281; do not replug yet"
          elif usb_has_product 1014; then
            notify_info "$scope" "Orchard Linux gadget is up; do not replug"
          else
            # gaster's "Unplug and replug" line starts the countdown. Do not
            # ask for physical actions on an Orchard state line before it.
            PATCH_REPLUG_PROMPTED=1
            notify_info "$scope" "device is away after PATCH; waiting for gaster's replug line; countdown follows"
          fi
        fi
      fi
      ;;

    *"USB now: Dfu"*)
      if _patch_countdown_active; then return 0; fi
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_FAILED" = 0 ]; then
        local state=plain
        declare -F usb_pwnd_state >/dev/null && state=$(usb_pwnd_state)
        if [ "$state" = pwned ]; then
          if [ "$PATCH_PWNED" = 0 ]; then
            PATCH_PWNED=1
            patch_stop_helper
            notify_ok "$scope" "pwned DFU reached (PWND); stay connected"
          fi
        elif [ "$PATCH_DFU_PLAIN_NOTED" = 0 ]; then
          PATCH_DFU_PLAIN_NOTED=1
          notify_info "$scope" "device is back in DFU without PWND yet; keep hands off, do not replug"
        fi
      fi
      ;;

    *"USB now: Recovery"*)
      _patch_countdown_active && return 0
      notify_info "$scope" "Recovery 05ac:1281 is transient; do not replug while it is present"
      ;;

    *"USB now: Normal"*)
      PATCH_FAILED=1
      patch_stop_helper
      notify_fail "$scope" "the iPad booted normal iOS; this attempt cannot continue"
      notify_action "$scope" "power it off completely, then enter a cold DFU from off"
      ;;

    *"device left DFU mode"*)
      if [ "$PATCH_IBSS" = 1 ]; then
        notify_info "$scope" "device left DFU after iBSS; the boot continues, do not replug"
      elif [ "$PATCH_FAILED" = 0 ]; then
        PATCH_FAILED=1
        patch_stop_helper
        notify_fail "$scope" "the device left DFU before pwned/iBSS"
        notify_action "$scope" "press Ctrl-C now; do NOT press Enter at a recovery prompt"
        notify_action "$scope" "power it off completely, enter a cold DFU, then rerun the stage"
      fi
      ;;

    *"tool time limit is up"*|*"Starting your iPad didn't work"*|*"problem: failed"*|*"interrupted by signal"*|*"gave up"*)
      if [ "$PATCH_FAILED" = 0 ]; then
        PATCH_FAILED=1
        patch_stop_helper
        notify_fail "$scope" "the installer or exploit ended this attempt"
        notify_action "$scope" "press Ctrl-C now; do NOT press Enter at a recovery prompt"
        notify_action "$scope" "power it off completely, enter a cold DFU, then rerun the stage"
      fi
      ;;
  esac
}
