#!/usr/bin/env bash
# STAGE 10-dfu — obtain exactly one 05ac:1227 DFU device.
# Responsibility: apply the reversible host preparation (rule 70, usbmuxd),
# prompt the operator for the physical DFU sequence, confirm one device and
# record it. It does not start Orchard, apply the USB profile or touch NAND.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=dfu
notify_section "stage 10-dfu"
notify_info "$SCOPE" "host preparation is reversible; the device stays under operator control"

if [ -n "$(orchard_launchers)" ]; then
  notify_fail "$SCOPE" "an Orchard launcher is already running:"
  orchard_launchers | sed 's/^/  /'
  notify_action "$SCOPE" "stop it with ./pipeline/run.sh --cleanup, then retry"
  exit 1
fi

host_dfu_prepare || exit 1
notify_info "$SCOPE" "autoprobe left at $(host_autoprobe_read); 20-boot applies the selected profile"

dfu_acquire "$SCOPE" \
  "Power the iPad off (hold Power 10-15s), connect USB, hold Home+Power together 10s, release Power and keep holding Home 10s; let go when DFU appears" \
  "${DFU_WAIT_SECONDS:-300}" || exit 1

dir=$(dfu_state_dir) || {
  notify_fail "$SCOPE" "recorded DFU device is no longer present"
  exit 1
}
serial=$(cat "$dir/serial" 2>/dev/null || true)
node=$(usb_node_for "$dir")
notify_info "$SCOPE" "serial=${serial:-unknown} node=$node"
host_old_scheme_enable "$dir" || exit 1
notify_action "$SCOPE" "next: 20-boot starts the single boot engine; do not touch the cable"
