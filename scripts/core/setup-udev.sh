#!/usr/bin/env bash
# Install the Orchard USB rule into /run (NixOS /etc is read-only).
# This grants the logged-in user write access to the xHCI port's `disable`
# control, so Orchard can reset the port after checkm8 instead of needing a
# manual cable replug. Requires polkit/sudo approval once.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
RULE=/run/udev/rules.d/70-orchard-installer.rules
[[ $EUID -eq 0 ]] && SUDO= || SUDO=pkexec

$SUDO install -D -m 0644 "$ROOT/scripts/core/orchard-rule.users" "$RULE"
$SUDO udevadm control --reload-rules
$SUDO udevadm trigger --action=add --subsystem-match=usb --attr-match=idVendor=05ac
echo "installed $RULE"
echo "check: ls -l /sys/devices/.../usb1-port1/disable"
