#!/usr/bin/env bash
# DEBUG (read-only): every 05ac USB device and its mode.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "Apple USB devices"
apple=$(usb_apple_devices)
if [ -z "$apple" ]; then
  debug_info "no 05ac device on USB"
  exit 0
fi

debug_apple_table
echo
while read -r d p; do
  debug_info "device $(basename "$d") 05ac:$p ($(usb_mode_name "$p"))"
  usb_describe "$d" "$p"
done <<<"$apple"

dfu=$(usb_product_dirs 1227 | grep -c . || true)
gadget=$(usb_product_dirs 1014 | grep -c . || true)
normal=$(usb_product_dirs 12a8 | grep -c . || true)
echo
[ "$dfu" -eq 1 ] && debug_ok "one DFU device (05ac:1227)" || {
  [ "$dfu" -eq 0 ] && debug_info "no DFU device (05ac:1227)" || debug_fail "$dfu DFU devices present"
}
[ "$gadget" -eq 1 ] && debug_ok "one Orchard Linux gadget (05ac:1014)" || {
  [ "$gadget" -eq 0 ] && debug_info "no Orchard Linux gadget (05ac:1014)" || debug_fail "$gadget Linux gadgets present"
}
[ "$normal" -eq 0 ] || debug_warn "05ac:12a8 normal-mode iOS device present; do not run DFU/checkm8 against it"
