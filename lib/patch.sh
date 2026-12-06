#!/usr/bin/env bash
# State-driven PATCH/replug guidance for the boot engine and the install stages.
#
# The USB bus is authoritative, never a countdown:
#   - before pwned DFU, a missing 05ac:1227 may need one unplug/replug;
#   - after pwned DFU/iBSS starts, USB drops are normal and must not prompt;
#   - a recovery prompt after a failure must not be auto-answered.
#
# Usage:
#   patch_watch_reset
#   tail -F "$log" | while IFS= read -r line; do
#     patch_watch_line "$SCOPE" "$line"
#   done
#
# Source lib/notify.sh and lib/usb.sh first.

patch_watch_reset() {
  PATCH_SEEN=0
  PATCH_PWNED=0
  PATCH_IBSS=0
  PATCH_REPLUG_PROMPTED=0
  PATCH_COUNTDOWN=0
  PATCH_FAILED=0
}

patch_watch_line() {
  local scope=$1 line=$2

  case "$line" in
    *"Stage: PATCH"*)
      PATCH_SEEN=1
      PATCH_PWNED=0
      PATCH_IBSS=0
      PATCH_REPLUG_PROMPTED=0
      PATCH_COUNTDOWN=0
      PATCH_FAILED=0
      notify_action "$scope" "================ PATCH REACHED ================"
      if [ "${PATCH_TIMING:-0 1 6 7}" = auto ]; then
        notify_action "$scope" "HANDS OFF: Orchard will power-cycle the USB port itself; do NOT unplug"
        notify_info "$scope" "port resets at ~${ORCHARD_PORT_RESET_SECONDS:-10}s after the drop, then every ~5.5s"
      else
        notify_action "$scope" "HOLD THE CABLE. Do NOT unplug until the countdown prints [0s]"
        notify_action "$scope" "schedule: [0s] unplug | [1s] plug back | [6s] unplug | [7s] plug back | [10s] hands off"
        notify_info "$scope" "the countdown starts at the tool's 'Unplug and replug the device now' line"
      fi
      ;;

    *"Unplug and replug the device now"*)
      # The proven schedule: two unplug/replug cycles, then wait for PWND.
      # Runs that used it (04:18, 13:11, 15:26) reached 05ac:1014; the
      # state-driven "wait 8 s then replug" variant did not.
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_COUNTDOWN" = 0 ] && [ "$PATCH_FAILED" = 0 ]; then
        PATCH_COUNTDOWN=1
        if [ "${PATCH_TIMING:-0 1 6 7}" = auto ]; then
          notify_action "$scope" "hands off: Orchard power-cycles the port itself (${ORCHARD_PORT_RESET_SECONDS:-10}s after the drop); do NOT unplug"
          return 0
        fi
        local -a t=(${PATCH_TIMING:-0 1 6 7})
        local start=${PATCH_START_DELAY:-0} prev=0 off idx=0 end bell=/dev/null
        if ( exec 3>/dev/tty ) 2>/dev/null; then bell=/dev/tty; fi
        exec 3>&- 2>/dev/null || true
        end=$(( ${t[${#t[@]}-1]} + 3 ))
        notify_action "$scope" "COUNTDOWN STARTS NOW: get the cable in hand"
        [ "$start" -gt 0 ] && sleep "$start"
        for off in "${t[@]}"; do
          idx=$((idx + 1))
          [ "$off" -gt "$prev" ] && sleep $((off - prev))
          prev=$off
          printf '\a' >"$bell" 2>/dev/null || true
          case "$idx" in
            1) notify_action "$scope" "[${off}s] NOW: UNPLUG the cable (plug back in at [${t[1]}s])" ;;
            2) notify_action "$scope" "[${off}s] NOW: PLUG IT BACK IN (hold; next unplug at [${t[2]}s])" ;;
            3) notify_action "$scope" "[${off}s] NOW: UNPLUG AGAIN (plug back in at [${t[3]}s])" ;;
            4) notify_action "$scope" "[${off}s] NOW: PLUG IT BACK IN and leave it; wait for PWND" ;;
            *) notify_action "$scope" "[${off}s] NOW: step $idx" ;;
          esac
          [ "$idx" -eq 2 ] && notify_info "$scope" "hold the cable; next: unplug again at [${t[2]}s]" || true
        done
        sleep 3
        notify_info "$scope" "[${end}s] DONE: do not touch the cable; PWND should follow within 120 s"
      fi
      ;;

    *"Now you can boot untrusted images."*)
      if [ "$PATCH_PWNED" = 0 ]; then
        PATCH_PWNED=1
        notify_ok "$scope" "pwned DFU reached; no replug is needed"
      fi
      ;;

    *"Sending the patched iBSS"*|*"Waiting for the iBSS"*|*"Sending the patched iBEC"*|*"iBSS is loading"*|*"Starting m1n1"*)
      if [ "$PATCH_IBSS" = 0 ]; then
        PATCH_IBSS=1
        notify_ok "$scope" "iBSS/m1n1 upload started; USB drops are expected, do not replug"
      fi
      ;;

    *"USB port reset: not needed, the device came back by itself"*)
      notify_info "$scope" "device self-recovered; leave the cable connected"
      ;;

    *"USB now: no Apple device"*)
      if [ "$PATCH_SEEN" = 1 ] && [ "$PATCH_PWNED" = 0 ] &&
         [ "$PATCH_IBSS" = 0 ] && [ "$PATCH_FAILED" = 0 ]; then
        if [ "$PATCH_COUNTDOWN" = 1 ]; then
          # The countdown just finished; re-enumeration can take a few more
          # seconds, and drop lines written during it arrive late. Give the
          # patched device a grace window before declaring failure.
          local grace=${PATCH_POST_WAIT:-20} gticks state
          [ "${PATCH_TIMING:-}" = auto ] && grace=$((grace + 15))
          notify_info "$scope" "waiting up to ${grace}s for the device after the countdown"
          gticks=$((grace * 2))
          while [ "$gticks" -gt 0 ]; do
            if usb_has_product 1227; then
              state=plain
              declare -F usb_pwnd_state >/dev/null && state=$(usb_pwnd_state)
              if [ "$state" = pwned ]; then
                notify_ok "$scope" "pwned DFU reached (PWND); stay connected"
              else
                notify_info "$scope" "device is back in DFU; gaster is still working, do not replug"
              fi
              return 0
            fi
            usb_has_product 1281 && { notify_info "$scope" "device is in Recovery 05ac:1281; do not replug"; return 0; }
            usb_has_product 1014 && { notify_info "$scope" "Orchard Linux gadget is up; do not replug"; return 0; }
            sleep 0.5
            gticks=$((gticks - 1))
          done
          PATCH_REPLUG_PROMPTED=1
          PATCH_FAILED=1
          notify_fail "$scope" "no Apple device ${grace}s after the replug countdown"
          notify_action "$scope" "press Ctrl-C; power off 10-15 s, enter a cold DFU, then retry"
          return 0
        fi
        [ "$PATCH_REPLUG_PROMPTED" = 0 ] || return 0
        # No countdown line yet: wait before touching the cable.
        local wait_s=${PATCH_WAIT_SECONDS:-8} ticks state
        notify_info "$scope" "waiting up to ${wait_s}s for the exploit to re-enumerate; do not touch the cable"
        ticks=$((wait_s * 2))
        while [ "$ticks" -gt 0 ]; do
          sleep 0.5
          ticks=$((ticks - 1))
          if usb_has_product 1227; then
            state=plain
            declare -F usb_pwnd_state >/dev/null && state=$(usb_pwnd_state)
            if [ "$state" = pwned ]; then
              notify_ok "$scope" "pwned DFU reached (PWND); stay connected"
            else
              notify_info "$scope" "device returned by itself (DFU without PWND); gaster is still working, do not replug"
            fi
            return 0
          fi
          if usb_has_product 1281; then
            notify_info "$scope" "device is in Recovery 05ac:1281; do not replug yet"
            return 0
          fi
          if usb_has_product 1014; then
            notify_info "$scope" "Orchard Linux gadget is up; do not replug"
            return 0
          fi
        done
        PATCH_REPLUG_PROMPTED=1
        notify_action "$scope" "still absent after ${wait_s}s: UNPLUG the cable and plug it back TWICE, about 2 s apart"
        # Second reminder with the timing spelled out, only while the device
        # stays away. The first line keeps the one "UNPLUG the cable" action.
        sleep 2
        if ! usb_has_product 1227 && ! usb_has_product 1281 && ! usb_has_product 1014; then
          notify_action "$scope" "second replug now: PLUG IT BACK IN AGAIN (2nd replug, ~2 s after the first)"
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
      notify_fail "$scope" "the iPad booted normal iOS; this attempt cannot continue"
      notify_action "$scope" "power it off completely, then enter a cold DFU from off"
      ;;

    *"device left DFU mode"*)
      if [ "$PATCH_IBSS" = 1 ]; then
        notify_info "$scope" "device left DFU after iBSS; the boot continues, do not replug"
      elif [ "$PATCH_FAILED" = 0 ]; then
        PATCH_FAILED=1
        notify_fail "$scope" "the device left DFU before pwned/iBSS"
        notify_action "$scope" "press Ctrl-C now; do NOT press Enter at a recovery prompt"
        notify_action "$scope" "power it off completely, enter a cold DFU, then rerun the stage"
      fi
      ;;

    *"problem: failed"*|*"Starting your iPad didn't work"*|*"tool time limit is up"*|*"interrupted by signal"*|*"gave up"*)
      if [ "$PATCH_FAILED" = 0 ]; then
        PATCH_FAILED=1
        notify_fail "$scope" "the installer or exploit ended this attempt"
        notify_action "$scope" "press Ctrl-C now; do NOT press Enter at a recovery prompt"
        notify_action "$scope" "power it off completely, enter a cold DFU, then rerun the stage"
      fi
      ;;
  esac
}
