#!/usr/bin/env bash
# DEBUG (read-only): the Orchard/m1n1 05ac:1014 gadget.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "Orchard Linux gadget"
dirs=$(usb_product_dirs 1014)
count=$(printf '%s\n' "$dirs" | grep -c . || true)
case "$count" in
  0)
    debug_info "no 05ac:1014 device; Linux is not running (or the gadget is not configured)"
    exit 1
    ;;
  1) debug_ok "exactly one 05ac:1014" ;;
  *) debug_fail "$count Linux gadgets present"; exit 1 ;;
esac

d=$(printf '%s\n' "$dirs" | head -1)
usb_describe "$d" 1014

config=$(cat "$d/bConfigurationValue" 2>/dev/null || true)
if [ "$config" = "1" ]; then
  debug_ok "bConfigurationValue=1 (gadget configured)"
elif [ -z "$config" ]; then
  debug_fail "bConfigurationValue is empty: gadget is not configured"
  debug_info "this is the NBD-flap signature; baseline profile needs drivers_autoprobe=1"
else
  debug_warn "unexpected bConfigurationValue=$config"
fi

echo
debug_info "interfaces:"
usb_interfaces "$d" | sed 's/^/  /'
if usb_interfaces "$d" | grep -qE 'cdc_ncm|cdc_ether'; then
  debug_ok "a CDC NCM/Ethernet interface is bound"
else
  debug_fail "no CDC NCM/Ethernet interface; the guest network cannot come up"
fi

ifc=$(net_ncm_iface 2>/dev/null || true)
if [ -n "$ifc" ]; then
  debug_info "host NCM interface: $ifc"
  ip -br addr show dev "$ifc" 2>/dev/null | sed 's/^/  /' || true
  if net_ncm_has_ip "$ifc"; then
    debug_ok "host address 172.16.42.2/30 is configured"
  else
    debug_warn "host address 172.16.42.2/30 is missing (30-guest-verify adds it)"
  fi
else
  debug_warn "no host NCM interface yet"
fi
