#!/usr/bin/env bash
# DEBUG (read-only): is the iPad in a usable checkm8 DFU state?
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

SCOPE=dfu
debug_section "DFU"
dirs=$(usb_product_dirs 1227)
count=$(printf '%s\n' "$dirs" | grep -c . || true)
case "$count" in
  0)
    debug_info "no 05ac:1227 device"
    debug_info "put the iPad in DFU: off 10-15s, Power 3s, Power+Home 10s, release Power, keep Home 5s"
    exit 1
    ;;
  1) debug_ok "exactly one 05ac:1227" ;;
  *) debug_fail "$count DFU devices; disconnect all but the iPad"; exit 1 ;;
esac

d=$(printf '%s\n' "$dirs" | head -1)
usb_describe "$d" 1227
node=$(usb_node_for "$d")
if [ -w "$node" ]; then
  debug_ok "DFU node is writable: $node"
else
  debug_fail "DFU node is not writable: $node"
  debug_info "check rule 70 in /run/udev and /etc/udev (./debug/udev.sh)"
fi
# A failed pwn leaves the BootROM USB stack unconfigured: the device still
# lists as 1227 but has no bConfigurationValue, and tools such as checkra1n
# wait for a DFU device they can never open. Only a power cycle clears it.
cfg=$(cat "$d/bConfigurationValue" 2>/dev/null || true)
if [ -z "$cfg" ]; then
  debug_fail "DFU is enumerated but unconfigured (no bConfigurationValue)"
  debug_action "power the iPad off 10-15 s and enter DFU from off; do not run an exploit on this state"
else
  debug_info "DFU configured: bConfigurationValue=$cfg"
fi

q=$(readlink -f "$d/port" 2>/dev/null || true)
q="$q/quirks"
if [ -r "$q" ]; then
  qv=$(cat "$q" 2>/dev/null || true)
  case "$qv" in
    ''|*[!0-9a-fA-F]*) debug_warn "USB port quirks unreadable: $q" ;;
    *)
      if [ $((0x$qv & 1)) -eq 1 ]; then
        debug_ok "USB port old enumeration scheme ON (quirks=$qv)"
      else
        debug_warn "USB port old enumeration scheme OFF (quirks=$qv); stage 10/20 or ./scripts/core/setup-udev.sh should set it"
      fi
      ;;
  esac
else
  debug_warn "USB port quirks not readable: $q"
fi

if host_mfi_bound "$d"; then
  debug_warn "apple_mfi_fastcharge is bound to $(basename "$d")"
  debug_info "baseline profile allows this until launch; minimal profile requires unbind"
else
  debug_ok "apple_mfi_fastcharge is not bound to the DFU device"
fi
if host_mfi_loaded; then
  debug_info "apple_mfi_fastcharge module is loaded"
else
  debug_info "apple_mfi_fastcharge module is not loaded"
fi
debug_info "drivers_autoprobe=$(host_autoprobe_read)"
debug_info "MFI block file: $([ -e "$MFI_BLOCK_FILE" ] && echo present || echo absent) ($MFI_BLOCK_FILE)"

if [ -n "$(orchard_launchers)" ]; then
  debug_fail "an Orchard launcher is already running:"
  orchard_launchers | sed 's/^/  /'
else
  debug_ok "no Orchard launcher"
fi
