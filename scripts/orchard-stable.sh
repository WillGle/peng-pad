#!/usr/bin/env bash
# Stable Orchard entry point for this host (NixOS: /etc is read-only).
# - uses a patched copy of the Orchard CLI whose udev-rule path is /run
# - clears the stale RAM-payload SSH host key before --ram commands
# - keeps the known libusb path for gaster
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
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
# Protect the laptop's xHCI port: Orchard's replug monitor power-cycles the
# port up to 3 times per failed attempt (ORCHARD_PORT_RESET_SECONDS, default
# 10 s). The operator replug is what produces PWND here, so the electrical
# resets are off by default. Set ORCHARD_PORT_RESET_SECONDS=10 to restore
# the old behaviour.
export ORCHARD_PORT_RESET_SECONDS=${ORCHARD_PORT_RESET_SECONDS:-0}

ensure_patched() {
  [ -x "$ORIG" ] || { echo "orchard not found at $ORIG" >&2; exit 1; }
  if [ ! -x "$PATCHED" ] || [ "$ORIG" -nt "$PATCHED" ]; then
    python3 - "$ORIG" "$PATCHED" <<'PY'
import sys
from pathlib import Path
src, dst = Path(sys.argv[1]), Path(sys.argv[2])
data = src.read_bytes()
old = b'/etc/udev/rules.d/70-orchard-installer.rules'
new = b'/run/udev/rules.d/70-orchard-installer.rules'
if data.count(old) == 0 and data.count(new) == 1:
    # The source is already built with the /run path (orchard-disklog):
    # keep it instead of failing on an unexpected string count.
    if not dst.exists():
        dst.write_bytes(data)
        dst.chmod(0o755)
    raise SystemExit(0)
if data.count(old) != 1:
    raise SystemExit('unexpected udev-rule string count in orchard binary')
dst.write_bytes(data.replace(old, new))
dst.chmod(0o755)
print(f'patched {src} -> {dst}', file=sys.stderr)
PY
  fi
}

ensure_rule() {
  if [ ! -f /run/udev/rules.d/70-orchard-installer.rules ]; then
    echo "WARN: /run/udev/rules.d/70-orchard-installer.rules missing." >&2
    echo "      Run scripts/setup-udev.sh (needs pkexec/sudo once)." >&2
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
