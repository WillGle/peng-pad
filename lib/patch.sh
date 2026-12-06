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
      PATCH_FAILED=0
      notify_action "$scope" "================ PATCH REACHED ================"
      notify_action "$scope" "do NOT unplug while the device is present; wait for the next ACTION"
      notify_info "$scope" "only 'USB now: no Apple device' can ask for one replug; pwned/iBSS means stay connected"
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
         [ "$PATCH_IBSS" = 0 ] && [ "$PATCH_REPLUG_PROMPTED" = 0 ] &&
         [ "$PATCH_FAILED" = 0 ]; then
        # gaster's own port reset can drop the device for a few hundred ms.
        # Wait, then ask the kernel, not the log line, before touching the cable.
        sleep 1
        if usb_has_product 1227; then
          notify_info "$scope" "device returned by itself; do not replug"
        elif usb_has_product 1281; then
          notify_info "$scope" "device is in Recovery 05ac:1281; do not replug yet"
        else
          PATCH_REPLUG_PROMPTED=1
          notify_action "$scope" "device is absent after 1 s: UNPLUG the cable, then PLUG IT BACK IN ONCE now"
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
