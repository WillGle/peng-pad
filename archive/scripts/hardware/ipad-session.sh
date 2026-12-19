#!/usr/bin/env bash
# Inspect or restart the iPad's labwc/qs session without touching greetd.
#
# Usage:
#   scripts/hardware/ipad-session.sh status [host]
#   scripts/hardware/ipad-session.sh restart-labwc [host]
#   scripts/hardware/ipad-session.sh restart-qs [host] [--timing]
#
# restart-qs refuses while the qs lock reports locked: killing qs under an
# active ext-session-lock left a black screen (F22). restart-labwc clears an
# orphaned lock by restarting the compositor; the login-session wrapper starts
# it again with OMARCHY_TOUCH_MODE=1 and the user's OMARCHY_START_LOCKED=0.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
MODE="${1:-status}"
shift || true
TIMING=0
SOFTWARE=0
HOST=""
for arg in "$@"; do
  case "$arg" in
    --timing) TIMING=1 ;;
    --software) SOFTWARE=1 ;;
    -*) echo "unknown option: $arg" >&2; exit 2 ;;
    *) HOST="$arg" ;;
  esac
done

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
  echo "iPad unreachable over Wi-Fi/USB. Wake it with Home/Power and connect USB data." >&2
  exit 1
fi

SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
echo "host=$HOST mode=$MODE timing=$TIMING"

remote_env() {
  cat <<'ENV'
export XDG_RUNTIME_DIR=/run/user/1000
export WAYLAND_DISPLAY=wayland-0
export XDG_CURRENT_DESKTOP=labwc
export XDG_SESSION_TYPE=wayland
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
export OMARCHY_PATH=/usr/share/omarchy
export QT_QPA_PLATFORM=wayland
export QT_QPA_PLATFORMTHEME=gtk3
export QT_QUICK_FRAME_SYNCHRONOUS_HOVER_INTERVAL=-1
export OMARCHY_TOUCH_MODE=1
export OMARCHY_START_LOCKED=0
export WLR_RENDERER=gles2
export WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128
export WLR_DRM_DEVICES=/dev/dri/card0
export WLR_SCENE_DISABLE_DIRECT_SCANOUT=1
export MESA_LOADER_DRIVER_OVERRIDE=zink
export PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1
export GSK_RENDERER=vulkan
export MESA_DISK_CACHE_SINGLE_FILE=1
export QSG_NO_DEPTH_BUFFER=1
export QSG_NO_STENCIL_BUFFER=1
unset LIBGL_ALWAYS_SOFTWARE QT_QUICK_BACKEND
ENV
}

case "$MODE" in
  status)
    "${SSH[@]}" 'bash -s' <<'REMOTE'
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
echo "== power =="
for f in capacity status current_now voltage_now temp health; do
  printf '%s=' "$f"; cat "/sys/class/power_supply/battery/$f" 2>/dev/null
done
echo "== session =="
loginctl list-sessions --no-legend 2>/dev/null
SID=$(loginctl list-sessions --no-legend 2>/dev/null | awk '$2==1000 {print $1; exit}')
[ -n "$SID" ] && loginctl show-session "$SID" -p Id -p Active -p State -p LockedHint -p Type -p Seat
echo "== processes =="
ps -o pid,etime,pcpu,rss,args -C labwc,qs 2>/dev/null
echo "== qs lock IPC =="
if pgrep -x qs >/dev/null; then
  qs -p /usr/share/omarchy/shell/shell.qml ipc call lock status 2>&1 || echo "lock IPC unavailable"
else
  echo "qs not running"
fi
echo "== env flags =="
qp=$(pgrep -x qs || true)
if [ -n "$qp" ]; then
  tr '\0' '\n' < "/proc/$qp/environ" | grep -E '^(OMARCHY_TOUCH_MODE|OMARCHY_START_LOCKED|QSG_RENDER_TIMING)=' || true
fi
echo "== screen =="
grim /tmp/session-status.png 2>&1 && ls -l /tmp/session-status.png
REMOTE
    "${SSH[@]}" 'cat /tmp/session-status.png' >"$ROOT/logs/session-status-$(date +%Y%m%d-%H%M%S).png" 2>/dev/null || true
    ;;

  restart-labwc)
    echo "WARNING: labwc restart closes every window; the session wrapper restarts it."
    "${SSH[@]}" 'bash -s' <<'REMOTE'
echo "== before =="
ps -o pid,etime,args -C labwc,qs 2>/dev/null
old=$(pgrep -x labwc || true)
if [ -z "$old" ]; then echo "labwc not running; nothing to restart"; exit 1; fi
kill -TERM "$old"
for i in $(seq 1 60); do
  sleep 1
  new=$(pgrep -x labwc || true)
  if [ -n "$new" ] && [ "$new" != "$old" ]; then
    echo "labwc restarted: $new after ${i}s"
    break
  fi
done
new=$(pgrep -x labwc || true)
if [ -z "$new" ] || [ "$new" = "$old" ]; then
  echo "labwc did not restart; check journalctl -t omarchy-session" >&2
  exit 1
fi
for i in $(seq 1 60); do
  sleep 1
  q=$(pgrep -x qs || true)
  [ -n "$q" ] && break
done
ps -o pid,etime,pcpu,rss,args -C labwc,qs 2>/dev/null
qp=$(pgrep -x qs || true)
if [ -n "$qp" ]; then
  tr '\0' '\n' < "/proc/$qp/environ" | grep -E '^(OMARCHY_TOUCH_MODE|OMARCHY_START_LOCKED)=' || true
  export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
  qs -p /usr/share/omarchy/shell/shell.qml ipc call lock status 2>&1 || true
  grim /tmp/post-labwc-restart.png 2>&1 && ls -l /tmp/post-labwc-restart.png
fi
REMOTE
    "${SSH[@]}" 'cat /tmp/post-labwc-restart.png' >"$ROOT/logs/post-labwc-restart-$(date +%Y%m%d-%H%M%S).png" 2>/dev/null || true
    ;;

  restart-qs)
    LOCKED=$("${SSH[@]}" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; if pgrep -x qs >/dev/null; then qs -p /usr/share/omarchy/shell/shell.qml ipc call lock isLocked 2>/dev/null || echo unknown; else echo none; fi' 2>/dev/null)
    echo "lock_state=$LOCKED"
    if [ "$LOCKED" = "true" ]; then
      echo "REFUSING: qs reports the session locked. Use restart-labwc or unlock first (F22)." >&2
      exit 3
    fi
    if [ "$LOCKED" = "unknown" ]; then
      echo "REFUSING: cannot read qs lock state; use restart-labwc if the screen is black." >&2
      exit 4
    fi
    if [ "$TIMING" = "1" ]; then
      QSENV='export QSG_RENDER_TIMING=1; export QT_LOGGING_RULES="qt.scenegraph.time.*=true"; export QT_MESSAGE_PATTERN="%{time process} %{message}"'
      QSLOG=/run/user/1000/omarchy-shell-timing.log
    else
      QSENV=':'
      QSLOG=/run/user/1000/omarchy-shell.log
    fi
    if [ "$SOFTWARE" = "1" ]; then
      QSENV="$QSENV; export LIBGL_ALWAYS_SOFTWARE=1; export QT_QUICK_BACKEND=software; unset MESA_LOADER_DRIVER_OVERRIDE PVR_I_WANT_A_BROKEN_VULKAN_DRIVER GSK_RENDERER"
      QSLOG="${QSLOG%.log}-software.log"
    fi
    # Build the remote script with the shared environment block.
    {
      echo 'set -u'
      remote_env
      echo "$QSENV"
      cat <<REMOTE
pkill -x qs 2>/dev/null || true
sleep 2
setsid qs -p /usr/share/omarchy/shell/shell.qml >"$QSLOG" 2>&1 </dev/null &
echo "qs started \$(date +%H:%M:%S) log=$QSLOG"
sleep 8
ps -o pid,etime,pcpu,rss,args -C qs 2>/dev/null
qp=\$(pgrep -x qs || true)
if [ -n "\$qp" ]; then
  tr '\\0' '\\n' < "/proc/\$qp/environ" | grep -E '^(OMARCHY_TOUCH_MODE|OMARCHY_START_LOCKED|QSG_RENDER_TIMING)=' || true
  grim /tmp/post-qs-restart.png 2>&1 && ls -l /tmp/post-qs-restart.png
fi
REMOTE
    } | "${SSH[@]}" 'bash -s'
    STAMP=$(date +%Y%m%d-%H%M%S)
    "${SSH[@]}" 'cat /tmp/post-qs-restart.png' >"$ROOT/logs/post-qs-restart-$STAMP.png" 2>/dev/null || true
    ;;

  *)
    echo "usage: $0 status|restart-labwc|restart-qs [host] [--timing]" >&2
    exit 2
    ;;
esac
