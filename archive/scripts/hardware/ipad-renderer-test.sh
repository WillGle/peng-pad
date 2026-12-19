#!/usr/bin/env bash
# Compare labwc renderers on the iPad with a synthetic panel animation.
#
# Usage: scripts/hardware/ipad-renderer-test.sh [pixman|gles2|vulkan] [ipc-target] [toggles]
#
# How it works:
# - copies the running labwc's environment;
# - pauses the login-session wrapper (so it does not restart labwc);
# - starts labwc with the chosen WLR_RENDERER and QSG_RENDER_TIMING=1;
# - lets labwc's autostart start qs, toggles a panel N times;
# - pulls the QSG log, parses only the toggling segment;
# - restores the normal gles2 labwc and qs.
#
# The screen goes black for a few seconds between compositors. SSH stays up.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
RENDERER="${1:-pixman}"
TARGET="${2:-omarchy.controlcenter}"
TOGGLES="${3:-12}"
INTERVAL="${4:-1.2}"
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/logs/renderer-$RENDERER-$STAMP.log"
SUMMARY="$ROOT/logs/renderer-$RENDERER-$STAMP.summary.txt"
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
echo "host=$HOST renderer=$RENDERER target=$TARGET toggles=$TOGGLES"

"${SSH[@]}" 'cat > /tmp/labwc-env-exec.py' <"$ROOT/scripts/hardware/labwc-env-exec.py"

restore() {
  "${SSH[@]}" 'bash -s' <<'REMOTE' >/dev/null 2>&1 || true
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
parent=$(cat /tmp/labwc-parent 2>/dev/null || true)
new=$(pgrep -x labwc | head -1 || true)
if [ -n "$new" ]; then kill -TERM "$new" 2>/dev/null || true; fi
for _ in $(seq 1 50); do pgrep -x labwc >/dev/null || break; sleep 0.2; done
if pgrep -x labwc >/dev/null && [ -n "$new" ]; then kill -KILL "$new" 2>/dev/null || true; fi
for _ in $(seq 1 25); do pgrep -x labwc >/dev/null || break; sleep 0.2; done
if [ -n "$parent" ]; then kill -CONT "$parent" 2>/dev/null || true; fi
rm -f /tmp/labwc-parent
for _ in $(seq 1 90); do pgrep -x labwc >/dev/null && break; sleep 0.5; done
for _ in $(seq 1 90); do pgrep -x qs >/dev/null && break; sleep 1; done
ps -o pid,etime,args -C labwc,qs 2>/dev/null
REMOTE
}
trap restore EXIT

echo "== switch labwc to $RENDERER =="
"${SSH[@]}" 'bash -s' <<REMOTE
set -u
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
old=\$(pgrep -x labwc | head -1)
if [ -z "\$old" ]; then echo "no running labwc"; exit 1; fi
parent=\$(ps -o ppid= -p "\$old" | tr -d ' ')
rm -f /tmp/labwc-environ.bin /tmp/labwc-parent
if ! cp /proc/\$old/environ /tmp/labwc-environ.bin; then echo "cannot save labwc env"; exit 1; fi
chmod 600 /tmp/labwc-environ.bin
echo "\$parent" > /tmp/labwc-parent
echo "old=\$old parent=\$parent"
kill -STOP "\$parent"
kill -TERM "\$old"
for _ in \$(seq 1 100); do pgrep -x labwc >/dev/null || break; sleep 0.2; done
if pgrep -x labwc >/dev/null; then
  echo "old labwc did not exit on TERM; sending KILL"
  kill -KILL "\$old" 2>/dev/null || true
  for _ in \$(seq 1 25); do pgrep -x labwc >/dev/null || break; sleep 0.2; done
fi
if pgrep -x labwc >/dev/null; then echo "old labwc did not exit"; kill -CONT "\$parent"; exit 1; fi
setsid python3 /tmp/labwc-env-exec.py /tmp/labwc-environ.bin "$RENDERER" -m > /tmp/labwc-$RENDERER.log 2>&1 &
new=
for _ in \$(seq 1 60); do new=\$(pgrep -x labwc | head -1); [ -n "\$new" ] && break; sleep 0.5; done
if [ -z "\$new" ]; then echo "new labwc failed"; tail -20 /tmp/labwc-$RENDERER.log; kill -CONT "\$parent"; exit 1; fi
echo "new=\$new"
tr '\0' '\n' < /proc/\$new/environ | grep -E '^(WLR_RENDERER|QT_QUICK_BACKEND|QSG_RENDER_TIMING)=' || true
qs=
for _ in \$(seq 1 100); do qs=\$(pgrep -x qs | head -1); [ -n "\$qs" ] && break; sleep 1; done
if [ -z "\$qs" ]; then echo "qs did not start"; tail -30 /tmp/labwc-$RENDERER.log; exit 1; fi
echo "qs=\$qs"
tr '\0' '\n' < /proc/\$qs/environ | grep -E '^(WLR_RENDERER|QT_QUICK_BACKEND|QSG_RENDER_TIMING|OMARCHY_TOUCH_MODE)=' || true
sleep 10
wc -l < /run/user/1000/omarchy-shell.log > /tmp/qs-log-before
echo "log_before=\$(cat /tmp/qs-log-before)"
for i in \$(seq 1 $TOGGLES); do
  qs -p /usr/share/omarchy/shell/shell.qml ipc call $TARGET toggle >/dev/null 2>&1 || true
  sleep $INTERVAL
done
qs -p /usr/share/omarchy/shell/shell.qml ipc call $TARGET close >/dev/null 2>&1 || true
sleep 2
echo "log_after=\$(wc -l < /run/user/1000/omarchy-shell.log)"
REMOTE

BEFORE=$("${SSH[@]}" 'cat /tmp/qs-log-before' 2>/dev/null | tr -d ' ')
"${SSH[@]}" 'cat /run/user/1000/omarchy-shell.log' >"$LOG" 2>/dev/null
if [ -z "$BEFORE" ] || [ ! -s "$LOG" ]; then
  echo "missing timing log or offset" >&2
  exit 1
fi
tail -n +$((BEFORE + 1)) "$LOG" >/tmp/renderer-segment.log
echo "== frame timing ($RENDERER, last $TOGGLES toggles) =="
python3 "$ROOT/scripts/hardware/parse-qs-timing.py" /tmp/renderer-segment.log | tee "$SUMMARY" | head -40
echo "log=$LOG summary=$SUMMARY"

restore
trap - EXIT
echo "restored normal labwc; verifying:"
"${SSH[@]}" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; ps -o pid,etime,args -C labwc,qs; tr "\0" "\n" < /proc/$(pgrep -x labwc)/environ | grep -E "^(WLR_RENDERER|QT_QUICK_BACKEND)=" || true' 2>&1 | tail -8
