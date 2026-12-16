#!/usr/bin/env bash
# STAGE 30-guest-verify — make the USB network usable and verify the guest.
# Responsibility: add 172.16.42.2/30 to the NCM interface, wait for SSH,
# confirm the expected root (NBD in disk mode), run the read-only baseline,
# then set BOOT_OK. It does not launch, wipe or install anything.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=guest
notify_section "stage 30-guest-verify"
notify_info "$SCOPE" "mode=$MODE profile=$PROFILE"

notify_info "$SCOPE" "waiting for the USB NCM interface (up to ${NCM_WAIT_SECONDS:-90}s)"
ifc=$(ncm_wait "${NCM_WAIT_SECONDS:-90}" "$SCOPE") || exit 1
notify_info "$SCOPE" "NCM interface: $ifc"
if ! net_ncm_has_ip "$ifc"; then
  need_root || {
    notify_fail "$SCOPE" "root is needed to add 172.16.42.2/30"
    notify_info "$SCOPE" "  sudo ip addr add 172.16.42.2/30 dev $ifc"
    notify_info "$SCOPE" "  sudo ip link set $ifc up"
    exit 1
  }
fi
if ! net_ensure_ncm_ip; then
  notify_fail "$SCOPE" "could not add 172.16.42.2/30 to $ifc"
  notify_action "$SCOPE" "run in another terminal, then retry this stage:"
  notify_info "$SCOPE" "  sudo ip addr add 172.16.42.2/30 dev $ifc"
  notify_info "$SCOPE" "  sudo ip link set $ifc up"
  exit 1
fi
notify_ok "$SCOPE" "host NCM $ifc has 172.16.42.2/30"

guest_wait "${GUEST_WAIT_SECONDS:-1800}" "$SCOPE" || {
  notify_fail "$SCOPE" "SSH did not answer; the guest may still be waiting for NBD"
  notify_info "$SCOPE" "inspect: ./debug/gadget.sh ; ./debug/net.sh ; ./debug/logs.sh"
  exit 1
}

root_src=$(guest_root_source)
notify_info "$SCOPE" "guest root: ${root_src:-unknown}"
if [ -z "$root_src" ]; then
  notify_fail "$SCOPE" "could not read the guest root source over SSH"
  exit 1
fi
case "$MODE" in
  disk)
    case "$root_src" in
      /dev/nbd*) notify_ok "$SCOPE" "disk mode: root is host-backed ($root_src)" ;;
      *)
        notify_fail "$SCOPE" "disk mode requires /dev/nbd*, got '$root_src'"
        notify_info "$SCOPE" "refusing to continue; a wipe would hit the running system"
        exit 1
        ;;
    esac
    ;;
  reference)
    notify_info "$SCOPE" "reference mode: root source is informational ($root_src)"
    ;;
esac

if ! guest_ssh sh -s <"$ROOT/scripts/core/hwcheck-baseline.sh"; then
  notify_fail "$SCOPE" "read-only baseline failed over SSH"
  exit 1
fi

# The full baseline above is intentionally verbose. Print a short, unambiguous
# summary after it so the stage tail does not end on a raw systemctl table.
failed=$(guest_ssh 'systemctl --failed --no-legend --no-pager 2>/dev/null' 2>/dev/null || true)
failed_count=$(printf '%s\n' "$failed" | grep -c . || true)
notify_info "$SCOPE" "baseline summary: root=${root_src:-unknown}, systemd failed units=$failed_count"
if [ "$failed_count" -gt 0 ]; then
  notify_warn "$SCOPE" "failed system units:"
  printf '%s\n' "$failed" | sed 's/^/  /'
fi
notify_ok "$SCOPE" "baseline complete; setting BOOT_OK=1"

gate_set BOOT_OK 1
notify_ok "$SCOPE" "BOOT_OK=1; boot workflow complete"
