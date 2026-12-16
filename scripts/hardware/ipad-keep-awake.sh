#!/usr/bin/env bash
# Keep the iPad awake for a test session: disable the shell idle service and
# hold a logind inhibitor for sleep+idle. Re-runnable; read-only otherwise.
# Usage: scripts/hardware/ipad-keep-awake.sh [host]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
HOST="${1:-${IPAD_HOST:-}}"
if [ -z "$HOST" ]; then
  for h in 172.16.42.1 192.168.1.104; do
    if timeout 5 ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
      -o StrictHostKeyChecking=no -o ConnectTimeout=3 "tablet@$h" true >/dev/null 2>&1; then
      HOST=$h
      break
    fi
  done
fi
if [ -z "$HOST" ]; then
  echo "iPad unreachable (USB/Wi-Fi); wake it and connect USB data" >&2
  exit 1
fi
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
echo "host=$HOST"
"${SSH[@]}" 'bash -s' <<'REMOTE'
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
if pgrep -x qs >/dev/null; then
  qs -p /usr/share/omarchy/shell/shell.qml ipc call idle disable 2>&1 || true
  qs -p /usr/share/omarchy/shell/shell.qml ipc call idle status 2>&1 || true
fi
if ! pgrep -f "systemd-inhibit.*ipad-work" >/dev/null; then
  setsid systemd-inhibit --what=sleep:idle --mode=block \
    --who=ipad-work --why="keep awake for Level 1 tests" \
    sleep infinity >/tmp/keep-awake.log 2>&1 </dev/null &
  sleep 1
fi
systemd-inhibit --list --no-pager 2>/dev/null | grep -E "ipad-work|sleep" | head -8 || true
ps -o pid,etime,args -C labwc,qs 2>/dev/null
REMOTE
