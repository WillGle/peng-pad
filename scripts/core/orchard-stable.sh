#!/usr/bin/env bash
# Stable Orchard entry point for this host (NixOS: /etc is read-only).
# - uses a patched copy of the Orchard CLI whose udev-rule path is /run
# - clears the stale RAM-payload SSH host key before --ram commands
# - keeps the known libusb path for gaster
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
ORIG=${ORCHARD_ORIG:-$HOME/.local/bin/orchard}
PATCHED=${ORCHARD_PATCHED:-$HOME/.local/bin/orchard-patched}
# One exploit binary for every route: 0.3.15 reached PWND on this iPad,
# 0.3.20 never did. Callers may still override ORCHARD_PATCHED.
if [ -z "${ORCHARD_PATCHED:-}" ] && [ -x "$HOME/.local/bin/orchard-disklog" ]; then
  PATCHED=$HOME/.local/bin/orchard-disklog
fi
RAM_KNOWN="$HOME/.cache/orchard/private/ram-ssh/network_known_hosts"
LIB=/nix/store/qfqamgswkdrm9klxw335dwcazlc5r2v9-libusb-1.0.29/lib
export LD_LIBRARY_PATH="$LIB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
# Keep Orchard's upstream port-reset watcher enabled (default 10 s, up to
# 3 resets). The proven 2026-12-06 20:21 boot had it enabled and PWND arrived
# via Orchard's port power-cycle ~12 s after PATCH (orchard log 027.1), while
# the operator's physical replugs alone never re-enumerated the device.
# Run 20261218-042506 exported =0 from here and the device stayed absent for
# the full 120 s gaster limit. A caller may still set
# ORCHARD_PORT_RESET_SECONDS explicitly to override the default.

# doctor/setup run the updated host CLI (orchard-patched, patched for /run).
# launch/install keep the frozen orchard-disklog (beb8d7a1…) untouched;
# ensure_patched never rewrites that frozen binary. The old 0.3.15
# orchard-nopodman is kept on disk for rollback only.
PODMANLESS=${ORCHARD_PODMANLESS:-$HOME/.local/bin/orchard-patched}
case "${1:-}" in
  doctor|setup)
    PATCHED=$PODMANLESS
    ;;
esac

ensure_patched() {
  # Never overwrite the frozen disklog exploit binary.
  case "$PATCHED" in
    */orchard-disklog|*/orchard-disklog-*) return 0 ;;
  esac
  [ -x "$ORIG" ] || { echo "orchard not found at $ORIG" >&2; exit 1; }
  if [ ! -x "$PATCHED" ] || [ "$ORIG" -nt "$PATCHED" ]; then
    python3 - "$ORIG" "$PATCHED" <<'PY'
import sys
from pathlib import Path
src, dst = Path(sys.argv[1]), Path(sys.argv[2])
data = src.read_bytes()
new = b'/run/udev/rules.d/70-orchard-installer.rules'
pairs = [
    (b'/etc/udev/rules.d/60-orchard-installer.rules', new),
    (b'/etc/udev/rules.d/70-orchard-installer.rules', new),
]
changed = False
for old, replacement in pairs:
    if old in data:
        data = data.replace(old, replacement)
        changed = True
if not changed:
    # Already built with the /run path (orchard-disklog or previous patch):
    # keep it instead of failing on an unexpected string count.
    if data.count(new) < 1:
        raise SystemExit('unexpected udev-rule string count in orchard binary')
    if not dst.exists() or dst.read_bytes() != data:
        dst.write_bytes(data)
        dst.chmod(0o755)
    raise SystemExit(0)
dst.write_bytes(data)
dst.chmod(0o755)
print(f'patched {src} -> {dst}', file=sys.stderr)
PY
  fi
}

ensure_rule() {
  if [ ! -f /run/udev/rules.d/70-orchard-installer.rules ]; then
    echo "WARN: /run/udev/rules.d/70-orchard-installer.rules missing." >&2
    echo "      Run scripts/core/setup-udev.sh (needs pkexec/sudo once)." >&2
  fi
}

clear_ram_key() {
  case " $* " in
    *" --ram "*)
      if [ -f "$RAM_KNOWN" ]; then
        ssh-keygen -R 172.16.42.1 -f "$RAM_KNOWN" >/dev/null 2>&1 || true
      fi
      ;;
  esac
}

ensure_patched
ensure_rule
clear_ram_key "$@"
exec "$PATCHED" "$@"
