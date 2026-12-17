#!/usr/bin/env bash
# State-driven PATCH/replug guidance for the boot engine and the install stages.
#
# The USB bus is authoritative, never a countdown:
#   - before pwned DFU, a missing 05ac:1227 may need one unplug/replug;
#   - after pwned DFU/iBSS starts, USB drops are normal and must not prompt;
#   - a recovery prompt after a failure must not be auto-answered.
#
# The replug countdown and the post-countdown USB watch run in a detached
# helper with absolute millisecond deadlines. The log reader never sleeps
# while the countdown runs, so PATCH/ACTION lines are emitted on time and
# PWND/iBSS/failure lines are handled as soon as they appear.
#
# Usage:
#   patch_watch_reset
#   tail -F "$log" | while IFS= read -r line; do
#     patch_watch_line "$SCOPE" "$line"
#   done
#   patch_stop_helper        # on cleanup
#
# Source lib/notify.sh and lib/usb.sh first.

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
  PATCH_FAILED=0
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
  local -a t=(${PATCH_TIMING:-0 1 6 7})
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
      1) notify_action "$scope" "[${off}s] UNPLUG NOW" ;;
      2) notify_action "$scope" "[${off}s] PLUG BACK NOW" ;;
      3) notify_action "$scope" "[${off}s] UNPLUG AGAIN NOW" ;;
      4) notify_action "$scope" "[${off}s] PLUG BACK NOW (then hands off)" ;;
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
    sleep 0.1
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
      PATCH_FAILED=0
      notify_step "$scope" "Stage: PATCH reached; gaster is working"
      if [ "${PATCH_TIMING:-0 1 6 7}" = auto ]; then
        notify_info "$scope" "hands off: Orchard power-cycles the port itself; do NOT unplug"
      else
        notify_info "$scope" "hold the cable; countdown: [0s] unplug, [1s] plug, [6s] unplug, [7s] plug"
      fi
      ;;

    *"Unplug and replug the device now"*)
      # The proven schedule: two unplug/replug cycles, then wait for PWND.
      # Runs that used it (04:18, 13:11, 15:26, 20:21) reached iBSS/1014.
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_COUNTDOWN" = 0 ] && [ "$PATCH_FAILED" = 0 ]; then
        PATCH_COUNTDOWN=1
        if [ "${PATCH_TIMING:-0 1 6 7}" = auto ]; then
          notify_info "$scope" "hands off: Orchard power-cycles the port itself; do NOT unplug"
          return 0
        fi
        notify_warn "$scope" "countdown starts now; get the cable"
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
      notify_info "$scope" "device self-recovered; leave the cable connected"
      ;;

    *"USB now: no Apple device"*)
      # Non-blocking: the countdown helper owns post-PATCH waiting. Before the
      # countdown line, report the state once without stalling the log reader.
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_PWNED" = 0 ] &&
         [ "$PATCH_IBSS" = 0 ] && [ "$PATCH_FAILED" = 0 ] &&
         [ "$PATCH_COUNTDOWN" = 0 ] && [ "$PATCH_REPLUG_PROMPTED" = 0 ]; then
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
          PATCH_REPLUG_PROMPTED=1
          notify_action "$scope" "still absent: UNPLUG the cable and plug it back TWICE, about 2 s apart"
        fi
      fi
      ;;

    *"USB now: Dfu"*)
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_FAILED" = 0 ]; then
        notify_info "$scope" "device is back in DFU; do not unplug"
      fi
      ;;

    *"USB now: Recovery"*)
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
