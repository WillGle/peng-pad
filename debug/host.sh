#!/usr/bin/env bash
# DEBUG (read-only): host USB/udev shape relevant to the pipeline.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "host"
debug_info "kernel: $(uname -r)"
debug_info "repo: $ROOT"
debug_info "lock: $(debug_lock_state) ($LOCK_FILE)"

echo
debug_info "udev rules (both locations):"
debug_rule_presence 70-orchard-installer.rules || debug_warn "rule 70 is missing; 10-dfu/60-dfu installs it"
debug_rule_presence 71-orchard-unbind-mfi.rules && debug_fail "rule 71 must be removed" ||
  debug_ok "rule 71 absent"

echo
if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
  debug_warn "usbmuxd is active; the pipeline stops it"
else
  debug_ok "usbmuxd inactive"
fi
if host_mfi_loaded; then
  debug_info "apple_mfi_fastcharge module is loaded"
else
  debug_info "apple_mfi_fastcharge module is not loaded"
fi
debug_info "drivers_autoprobe=$(host_autoprobe_read)"
if [ -e "$MFI_BLOCK_FILE" ]; then
  debug_info "MFI block present: $MFI_BLOCK_FILE"
else
  debug_info "MFI block absent: $MFI_BLOCK_FILE"
fi

echo
if lsblk 2>/dev/null | grep -qi nbd; then
  debug_warn "an NBD device is present:"
  lsblk 2>/dev/null | grep -i nbd | sed 's/^/  /'
else
  debug_ok "no NBD device"
fi
if mount 2>/dev/null | grep -qiE 'nbd|ipad-work'; then
  debug_warn "an NBD/ipad-work mount is present"
fi

echo
if [ -n "$(pipeline_busy_processes)" ]; then
  debug_warn "pipeline-relevant processes:"
  pipeline_busy_processes | sed 's/^/  /'
else
  debug_ok "no Orchard/installer/restore process"
fi
