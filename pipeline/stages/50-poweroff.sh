#!/usr/bin/env bash
# STAGE 50-poweroff — cleanly stop the host-backed guest and its disk server.
# Responsibility: request guest poweroff, stop the pipeline engine, confirm
# 05ac:1014 is gone, then set POWEROFF_OK. No wipe, install or DFU.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=poweroff
notify_section "stage 50-poweroff"
gate_require WIPE_OK "the poweroff stage" || exit 1

if guest_alive; then
  notify_step "$SCOPE" "requesting clean poweroff from the guest"
  timeout 20 ssh "${GUEST_SSH_OPTS[@]}" "$GUEST" 'systemctl --no-ask-password poweroff' \
    >/dev/null 2>&1 || true
  for _ in $(seq 1 40); do
    guest_alive || break
    sleep 1
  done
  if guest_alive; then
    notify_warn "$SCOPE" "SSH still answers; stopping the disk server will cut it"
  else
    notify_ok "$SCOPE" "guest SSH is down"
  fi
else
  notify_info "$SCOPE" "guest SSH is already down"
fi

if [ -n "$(state_get ENGINE_PID)" ]; then
  engine_stop
fi

notify_step "$SCOPE" "waiting for 05ac:1014 to disappear"
# Give the gadget a short grace period after the engine/Orchard exit.
for _ in $(seq 1 30); do
  usb_has_product 1014 || break
  sleep 1
done
if usb_has_product 1014; then
  notify_warn "$SCOPE" "05ac:1014 is still present after stopping the engine"
  notify_action "$SCOPE" "the iPad is still powered on; hold Power 10-15s until the screen stays black"
  notify_info "$SCOPE" "the engine is already stopped; only the iPad's USB gadget remains"
  confirm "Power the iPad off completely (hold Power 10-15s), then continue" || exit 1
  limit=${POWEROFF_WAIT_SECONDS:-300}
  notify_info "$SCOPE" "checking every second for up to ${limit}s"
  if ! wait_product_absent 1014 "$limit" "$SCOPE" 15; then
    notify_fail "$SCOPE" "05ac:1014 is still present; the iPad did not power off"
    notify_action "$SCOPE" "hold Power 10-15s, then retry: ./pipeline/run.sh install --from 50-poweroff"
    notify_action "$SCOPE" "do not enter DFU while 1014 is still enumerated"
    exit 1
  fi
fi
notify_ok "$SCOPE" "05ac:1014 is gone; the host-backed guest is stopped"

state_load || PSTATE=()
remaining=$(usb_apple_devices)
if [ -n "$remaining" ]; then
  while read -r d p; do
    notify_info "$SCOPE" "remaining Apple USB: $(basename "$d") 05ac:$p ($(usb_mode_name "$p"))"
  done <<<"$remaining"
else
  notify_action "$SCOPE" "no 05ac device on USB; enter DFU in stage 60"
fi

gate_set POWEROFF_OK 1
notify_ok "$SCOPE" "POWEROFF_OK=1; next stage enters DFU a second time"
