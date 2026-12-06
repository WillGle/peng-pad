#!/usr/bin/env bash
# STAGE 90-verify — verify the installed system.
# Responsibility: prove root is internal /dev/asp0n1p2, the OS is Omarchy,
# and systemd has no failed units; then set VERIFY_OK. Read-only on the guest.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=verify
notify_section "stage 90-verify"
gate_require INSTALLED_BOOT_OK "the verify stage" || exit 1

if ! guest_alive; then
  ifc=$(net_ncm_iface 2>/dev/null || true)
  [ -n "$ifc" ] && net_ensure_ncm_ip >/dev/null 2>&1 || true
  guest_wait "${GUEST_WAIT_SECONDS:-1800}" "$SCOPE" || {
    notify_fail "$SCOPE" "installed system is not reachable at $GUEST"
    notify_info "$SCOPE" "inspect ./debug/guest.sh and ./debug/net.sh"
    exit 1
  }
fi

root_src=$(guest_root_source)
notify_info "$SCOPE" "root source: ${root_src:-unknown}"
case "$root_src" in
  /dev/asp0n1p2) notify_ok "$SCOPE" "root is the internal partition /dev/asp0n1p2" ;;
  /dev/nbd*)
    notify_fail "$SCOPE" "root is still host-backed ($root_src); the install did not take effect"
    exit 1
    ;;
  *)
    notify_fail "$SCOPE" "unexpected root source: '${root_src:-unknown}'"
    exit 1
    ;;
esac

os_id=$(guest_ssh 'grep -m1 "^ID=" /etc/os-release 2>/dev/null' 2>/dev/null || true)
notify_info "$SCOPE" "os-release: ${os_id:-unknown}"
printf '%s\n' "$os_id" | grep -q '^ID=omarchy' ||
  { notify_fail "$SCOPE" "installed OS is not Omarchy: ${os_id:-unknown}"; exit 1; }

state=$(guest_ssh 'systemctl is-system-running 2>/dev/null || true' 2>/dev/null || true)
notify_info "$SCOPE" "systemd state: ${state:-unknown}"
failed=$(guest_ssh 'systemctl --failed --no-legend --no-pager 2>/dev/null' 2>/dev/null || true)
if [ -n "$failed" ]; then
  notify_fail "$SCOPE" "systemd has failed units:"
  printf '%s\n' "$failed" | sed 's/^/  /'
  exit 1
fi
notify_ok "$SCOPE" "no failed systemd units"

notify_step "$SCOPE" "read-only final report"
guest_ssh '
  echo "== uname =="; uname -a
  echo "== os =="; sed -n "1,8p" /etc/os-release
  echo "== block =="; lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
  echo "== root =="; findmnt -rn -o SOURCE,TARGET,FSTYPE /
  echo "== memory =="; free -h
' || {
  notify_fail "$SCOPE" "final read-only report failed"
  exit 1
}

gate_set VERIFY_OK 1
notify_ok "$SCOPE" "VERIFY_OK=1; install workflow complete"
