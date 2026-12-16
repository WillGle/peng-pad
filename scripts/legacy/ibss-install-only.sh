#!/usr/bin/env bash
# DEPRECATED. Use scripts/core/ibss-install-pty.sh.
#
# The non-PTY variant did not provide the account-screen Enter handling and
# hardcoded USB location 1-1. The PTY variant is the path that succeeded on
# 2026-12-04 06:58 and has been updated for any USB location.
set -euo pipefail
cat <<'EOF'
DEPRECATED: scripts/legacy/ibss-install-only.sh

Use:
  ./scripts/core/ibss-install-pty.sh

It waits for DFU, handles the account screen through a PTY, uses the stable
Orchard wrapper, and asks for ERASE before writing internal storage.
EOF
exit 2
