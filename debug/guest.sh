#!/usr/bin/env bash
# DEBUG (read-only, on the guest): is Linux alive, and what does it look like?
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "guest"
ifc=$(net_ncm_iface 2>/dev/null || true)
if [ -n "$ifc" ]; then
  if net_ncm_has_ip "$ifc"; then
    debug_ok "host NCM $ifc has 172.16.42.2/30"
  else
    debug_warn "host NCM $ifc has no 172.16.42.2/30; run ./debug/net.sh"
  fi
fi

if ! guest_alive; then
  debug_fail "no SSH to $GUEST"
  debug_info "check ./debug/usb.sh (1014 configuration / cdc_ncm), ./debug/net.sh and ./debug/logs.sh"
  exit 1
fi
debug_ok "SSH is up: $GUEST"

guest_ssh sh -s <<'EOF'
printf '\n== identity ==\n'
uname -a
sed -n '1,6p' /etc/os-release 2>/dev/null
uptime

printf '\n== root / block ==\n'
findmnt -rn -o TARGET,SOURCE,FSTYPE /
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS 2>/dev/null | sed -n '1,20p'

printf '\n== network ==\n'
ip -br addr 2>/dev/null
ip route 2>/dev/null | sed -n '1,5p'

printf '\n== memory ==\n'
free -m 2>/dev/null

printf '\n== nbd / systemd ==\n'
systemctl is-active nbd-client 2>/dev/null || true
systemctl is-system-running 2>/dev/null || true
systemctl --failed --no-legend --no-pager 2>/dev/null | sed -n '1,10p'
EOF

root_src=$(guest_root_source)
debug_info "guest root source: ${root_src:-unknown}"
case "$root_src" in
  /dev/nbd*) debug_info "host-backed NBD root (boot workflow)" ;;
  /dev/asp0n1p2) debug_info "internal installed root (install workflow)" ;;
  '') : ;;
  *) debug_warn "unexpected root source: $root_src" ;;
esac
