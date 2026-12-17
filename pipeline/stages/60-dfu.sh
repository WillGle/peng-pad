#!/usr/bin/env bash
# STAGE 60-dfu — second DFU entry for the internal install.
# Responsibility: re-check the reversible host preparation, prompt for a cold
# iPad in DFU, confirm exactly one 05ac:1227 and record it, then set DFU2_OK.
# No installer call, no wipe, no automatic DFU.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=dfu2
notify_section "stage 60-dfu"
gate_require POWEROFF_OK "the second DFU stage" || exit 1

if [ -n "$(orchard_launchers)" ]; then
  notify_fail "$SCOPE" "an Orchard launcher is already running:"
  orchard_launchers | sed 's/^/  /'
  notify_action "$SCOPE" "stop it with ./pipeline/run.sh --cleanup, then retry"
  exit 1
fi

host_dfu_prepare || exit 1
dfu_acquire "$SCOPE" \
  "With the iPad completely off, connect USB; hold Home+Power together 10s, let go of Power, keep holding Home 10s; let go when DFU appears" \
  "${DFU_WAIT_SECONDS:-300}" || exit 1

dir=$(dfu_state_dir) || {
  notify_fail "$SCOPE" "recorded DFU device is no longer present"
  exit 1
}
serial=$(cat "$dir/serial" 2>/dev/null || true)
notify_info "$SCOPE" "serial=${serial:-unknown} node=$(usb_node_for "$dir")"
notify_action "$SCOPE" "keep the cable connected; 70-install runs the proven installer"

gate_set DFU2_OK 1
notify_ok "$SCOPE" "DFU2_OK=1; next stage installs to internal storage"
