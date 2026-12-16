#!/usr/bin/env bash
# Minimal-shell baseline: stop qs, run a full-screen foot terminal that updates
# text continuously, measure labwc/foot CPU/RAM, then restore qs.
# Usage: scripts/hardware/ipad-minimal-test.sh [seconds]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
SECONDS_TEST="${1:-25}"
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/logs/minimal-shell-$STAMP.log"
mkdir -p "$ROOT/logs"

HOST="${IPAD_HOST:-}"
if [ -z "$HOST" ]; then
  for h in 192.168.1.104 172.16.42.1; do
    if timeout 5 ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
      -o StrictHostKeyChecking=no -o ConnectTimeout=3 "tablet@$h" true >/dev/null 2>&1; then
      HOST=$h
      break
    fi
  done
fi
if [ -z "$HOST" ]; then
  echo "iPad unreachable (Wi-Fi/USB)" >&2
  exit 1
fi
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
echo "host=$HOST seconds=$SECONDS_TEST"

"${SSH[@]}" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; qs -p /usr/share/omarchy/shell/shell.qml ipc call lock isLocked 2>&1' 2>&1 | tail -2
"${SSH[@]}" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; pkill -x qs 2>/dev/null || true; sleep 2; pkill -x foot 2>/dev/null || true; setsid foot --fullscreen --app-id=ipad-minimal-test sh -c "while :; do date +%T.%N; sleep 0.05; done" >/tmp/foot-minimal.log 2>&1 & echo foot_started; sleep 4; ps -o pid,etime,pcpu,rss,args -C foot,labwc,qs; free -m' 2>&1 | tail -12
echo "== measure ${SECONDS_TEST}s with foot only =="
sleep "$SECONDS_TEST"
"${SSH[@]}" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; echo "== ps =="; ps -o pid,etime,pcpu,rss,args -C foot,labwc,qs; echo "== 5s labwc cpu =="; p=$(pgrep -x labwc); u1=$(awk "{print \$14}" /proc/$p/stat); s1=$(awk "{print \$15}" /proc/$p/stat); hz=$(getconf CLK_TCK); sleep 5; u2=$(awk "{print \$14}" /proc/$p/stat); s2=$(awk "{print \$15}" /proc/$p/stat); echo "labwc_5s=$(( (u2+s2-u1-s1)*100/(hz*5) ))%"; echo "== free =="; free -m; echo "== screenshot =="; grim /tmp/minimal-test.png 2>&1; ls -l /tmp/minimal-test.png' 2>&1 | tee -a "$LOG" | tail -15
"${SSH[@]}" 'cat /tmp/minimal-test.png' >"$ROOT/logs/minimal-test-$STAMP.png" 2>/dev/null || true
echo "== restore qs =="
"${SSH[@]}" 'pkill -x foot 2>/dev/null || true'
scripts/hardware/ipad-session.sh restart-qs 2>&1 | tail -8
echo "log=$LOG screenshot=$ROOT/logs/minimal-test-$STAMP.png"
