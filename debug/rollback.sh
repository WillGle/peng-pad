#!/usr/bin/env bash
# DEBUG (read-only): is the iPadOS rollback path still available?
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

IPSW=$ROOT/firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw
IPSW_BYTES=2963007018
IPSW_SHA=8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3

debug_section "iPadOS rollback readiness"
debug_info "document: docs/reference/ROLLBACK-IPADOS.md"

if [ -f "$IPSW" ]; then
  bytes=$(stat -c %s "$IPSW")
  debug_info "IPSW: $IPSW ($bytes bytes)"
  if [ "$bytes" = "$IPSW_BYTES" ]; then
    debug_ok "IPSW size matches the expected $IPSW_BYTES bytes"
  else
    debug_fail "IPSW size is $bytes, expected $IPSW_BYTES"
  fi
  if [ "${1:-}" = "--hash" ]; then
    got=$(sha256sum "$IPSW" | awk '{print $1}')
    if [ "$got" = "$IPSW_SHA" ]; then
      debug_ok "IPSW SHA-256 matches"
    else
      debug_fail "IPSW SHA-256 mismatch: got $got"
    fi
  else
    debug_info "expected SHA-256: $IPSW_SHA (pass --hash to verify)"
  fi
else
  debug_fail "IPSW missing: $IPSW"
fi

echo
if command -v idevicerestore >/dev/null 2>&1; then
  debug_ok "idevicerestore: $(command -v idevicerestore)"
elif command -v nix-shell >/dev/null 2>&1; then
  debug_ok "idevicerestore available through nix-shell (rollback helper)"
else
  debug_fail "idevicerestore not found in PATH and nix-shell is missing"
fi
if [ -x "$ROOT/scripts/recovery/idevicerestore-reset.sh" ]; then
  debug_ok "rollback helper: scripts/recovery/idevicerestore-reset.sh"
else
  debug_fail "rollback helper missing: scripts/recovery/idevicerestore-reset.sh"
fi

echo
debug_info "rollback is a separate destructive operation; it is never automatic"
debug_action "read docs/reference/ROLLBACK-IPADOS.md and confirm Apple signing before running it"

if [ ! -f "$IPSW" ] ||
   { ! command -v idevicerestore >/dev/null 2>&1 && ! command -v nix-shell >/dev/null 2>&1; }; then
  exit 1
fi
exit 0
