#!/usr/bin/env bash
# DEBUG (read-only): udev rules and device-node permissions for Orchard.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "udev rules"
for name in 70-orchard-installer.rules 71-orchard-unbind-mfi.rules; do
  debug_info "$name:"
  debug_rule_presence "$name" || true
done

if [ -f "$RULE_70" ]; then
  debug_ok "rule 70 is active from /run; usbmuxd is kept stopped"
  if grep -q 'port/quirks' "$RULE_70"; then
    debug_ok "rule 70 has the old-scheme port quirk line"
  else
    debug_warn "rule 70 lacks the old-scheme port quirk line; stage 10 refreshes it"
  fi
  debug_info "old-scheme line of $RULE_70:"
  grep 'port/quirks' "$RULE_70" | sed 's/^/  /' || true
else
  debug_warn "rule 70 is not installed in /run; 10-dfu or 60-dfu will install it"
fi

debug_section "Orchard USB access"
# Use the already-patched binary directly: scripts/core/orchard-stable.sh may write
# an updated patched copy, which a read-only debug tool must not do.
patched=${ORCHARD_PATCHED:-$HOME/.local/bin/orchard-patched}
if [ -x "$patched" ]; then
  doctor=$("$patched" doctor 2>&1 || true)
  if printf '%s\n' "$doctor" | grep -q 'USB access.*ready'; then
    debug_ok "orchard doctor: USB access ready"
  else
    debug_fail "orchard doctor: USB access NOT ready"
    printf '%s\n' "$doctor" | sed -n '1,12p' | sed 's/^/  /'
  fi
else
  debug_info "patched Orchard binary not present: $patched"
  debug_info "stage 70-install checks the wrapper and doctor before installing"
fi

debug_section "device nodes"
apple=$(usb_apple_devices)
if [ -z "$apple" ]; then
  debug_info "no 05ac device; nothing to permission-check"
else
  while read -r d p; do
    node=$(usb_node_for "$d")
    if [ -w "$node" ]; then
      debug_ok "$(basename "$d") 05ac:$p node=$node is writable"
    else
      debug_fail "$(basename "$d") 05ac:$p node=$node is NOT writable"
    fi
  done <<<"$apple"
fi

if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
  debug_warn "usbmuxd is active; run ./pipeline/run.sh --from 10-dfu to stop it"
else
  debug_ok "usbmuxd inactive"
fi
