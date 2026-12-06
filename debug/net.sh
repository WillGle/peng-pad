#!/usr/bin/env bash
# DEBUG (read-only): host-side USB networking. Never adds an address.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "host network"
ifc=$(net_ncm_iface 2>/dev/null || true)
if [ -n "$ifc" ]; then
  debug_info "NCM interface: $ifc"
  ip -br addr show dev "$ifc" 2>/dev/null | sed 's/^/  /' || true
  if net_ncm_has_ip "$ifc"; then
    debug_ok "172.16.42.2/30 is configured"
  else
    debug_warn "172.16.42.2/30 is missing; 30-guest-verify adds it with sudo"
  fi
else
  debug_fail "no NCM/Ethernet interface found"
fi

echo
debug_info "link state:"
ip -br link 2>/dev/null | sed 's/^/  /' || true
echo
debug_info "IPv4 routes:"
ip -4 route 2>/dev/null | sed 's/^/  /' || true

echo
if ping -c 1 -W 1 172.16.42.1 >/dev/null 2>&1; then
  debug_ok "guest 172.16.42.1 answers ping"
else
  debug_warn "guest 172.16.42.1 does not answer ping"
fi
