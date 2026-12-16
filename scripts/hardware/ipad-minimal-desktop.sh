#!/usr/bin/env bash
# Run the minimal desktop (labwc + waybar + foot + wvkbd + mako) on VT2.
# The VT1 Omarchy/qs session is never touched. Each run gets unique remote
# artifacts so a failed openvt can never surface a stale screenshot.
# Usage: scripts/hardware/ipad-minimal-desktop.sh [pixman|gles2] [hold-seconds]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
R="${1:-pixman}"
HOLD="${2:-30}"
MODE="${3:-type}"
case "$R" in pixman|gles2) ;; *) echo "renderer must be pixman|gles2" >&2; exit 2 ;; esac
case "$HOLD" in ''|*[!0-9]*) echo "hold must be integer seconds" >&2; exit 2 ;; esac
case "$MODE" in type|touch) ;; *) echo "mode must be type|touch" >&2; exit 2 ;; esac
PASS=$(cat "$ROOT/secrets/password.txt")
STAMP=$(date +%Y%m%d-%H%M%S)
RUNID="$STAMP"
LOG="$ROOT/logs/minimal-desktop-$R-$STAMP.log"
SHOT1="$ROOT/logs/minimal-desktop-$R-$STAMP-1.png"
SHOT2="$ROOT/logs/minimal-desktop-$R-$STAMP-2.png"
REMOTE_LOG="/tmp/vt2desktop-$R-$RUNID.log"
REMOTE_SHOT1="/tmp/vt2desktop-$R-$RUNID-1.png"
REMOTE_SHOT2="/tmp/vt2desktop-$R-$RUNID-2.png"
REMOTE_DONE="/tmp/vt2desktop-$R-$RUNID.done"
mkdir -p "$ROOT/logs"

HOST="${IPAD_HOST:-}"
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
  echo "iPad unreachable (USB/Wi-Fi)" >&2
  exit 1
fi
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
echo "host=$HOST renderer=$R hold=${HOLD}s mode=$MODE run=$RUNID"

# Push the minimal desktop configs.
"${SSH[@]}" 'mkdir -p /tmp/ipad-work/waybar /tmp/labwc-test-config/labwc'
"${SSH[@]}" 'cat > /tmp/ipad-work/waybar/config' <"$ROOT/ipad-config/desktop/minimal-desktop/waybar-config.json"
"${SSH[@]}" 'cat > /tmp/ipad-work/waybar/style.css' <"$ROOT/ipad-config/desktop/minimal-desktop/waybar-style.css"
"${SSH[@]}" 'cat > /tmp/labwc-test-config/labwc/rc.xml' <"$ROOT/ipad-config/desktop/minimal-desktop/labwc-rc.xml"
"${SSH[@]}" 'cat > /tmp/labwc-test-config/labwc/autostart' <"$ROOT/ipad-config/desktop/minimal-desktop/labwc-autostart"
"${SSH[@]}" 'chmod +x /tmp/labwc-test-config/labwc/autostart'
"${SSH[@]}" 'cat > /tmp/ipad-work/kbd-toggle.sh' <"$ROOT/ipad-config/desktop/minimal-desktop/kbd-toggle.sh"
"${SSH[@]}" 'chmod +x /tmp/ipad-work/kbd-toggle.sh'
"${SSH[@]}" 'cat > /tmp/ipad-work/foot.ini' <"$ROOT/ipad-config/desktop/foot.ini"
if ! "${SSH[@]}" 'foot -C -c /tmp/ipad-work/foot.ini' >/dev/null 2>&1; then
  echo "foot.ini failed validation on the iPad" >&2
  exit 2
fi

# Build the remote runner with literal $ signs, then substitute the run params.
REMOTE=/tmp/ipad-vt2desktop.sh
cat >"$REMOTE" <<'EOS'
#!/bin/sh
set -u
R="__R__"
HOLD="__HOLD__"
MODE="__MODE__"
RUNID="__RUNID__"
DIR=/tmp/ipad-work
LOG="/tmp/vt2desktop-$R-$RUNID.log"
DONE="/tmp/vt2desktop-$R-$RUNID.done"
SHOT1="/tmp/vt2desktop-$R-$RUNID-1.png"
SHOT2="/tmp/vt2desktop-$R-$RUNID-2.png"
: >"$LOG"
echo "run=$RUNID renderer=$R hold=$HOLD start=$(date +%s.%N)" >>"$LOG"

switch_back() {
  python3 - <<'PY'
import fcntl, os
try:
    t = os.open('/dev/tty0', os.O_RDWR)
    fcntl.ioctl(t, 0x5606, 1)
    fcntl.ioctl(t, 0x5607, 1)
    os.close(t)
except OSError:
    pass
PY
}

tmux_as_tablet() {
  setpriv --reuid=1000 --regid=1000 --init-groups env \
    HOME=/home/tablet USER=tablet XDG_RUNTIME_DIR=/run/user/1000 TERM=xterm-256color \
    tmux -L minimal "$@"
}

kill_tmux() {
  tmux_as_tablet kill-server 2>/dev/null || true
  pkill -u 1000 -f "tmux -L minimal" 2>/dev/null || true
}

cleanup() {
  trap - EXIT INT TERM
  [ -n "${EV:-}" ] && kill "$EV" 2>/dev/null || true
  for pfile in "$DIR/foot.pid" "$DIR/waybar.pid" "$DIR/wvkbd-vt2.pid" "$DIR/mako.pid"; do
    p=$(cat "$pfile" 2>/dev/null || true)
    [ -n "${p:-}" ] && kill -TERM "$p" 2>/dev/null || true
  done
  kill_tmux
  [ -n "${L:-}" ] && kill -TERM "$L" 2>/dev/null || true
  sleep 1
  for pfile in "$DIR/foot.pid" "$DIR/waybar.pid" "$DIR/wvkbd-vt2.pid" "$DIR/mako.pid"; do
    p=$(cat "$pfile" 2>/dev/null || true)
    [ -n "${p:-}" ] && kill -KILL "$p" 2>/dev/null || true
  done
  kill_tmux
  [ -n "${L:-}" ] && kill -KILL "$L" 2>/dev/null || true
  rm -f "$DIR/foot.pid" "$DIR/waybar.pid" "$DIR/wvkbd-vt2.pid" "$DIR/mako.pid"
  switch_back
  sleep 1
  echo "status=done end=$(date +%s.%N)" >>"$LOG"
  : >"$DONE"
}
trap cleanup EXIT INT TERM

# Pre-clean only this test's leftovers; never touch the VT1 session.
kill_tmux
rm -f "$DIR/foot.pid" "$DIR/waybar.pid" "$DIR/wvkbd-vt2.pid" "$DIR/mako.pid"
rm -f /run/user/1000/wayland-1 /run/user/1000/wayland-1.lock \
      /run/user/1000/wayland-2 /run/user/1000/wayland-2.lock

if [ "$R" = gles2 ]; then
  EXTRA="MESA_LOADER_DRIVER_OVERRIDE=zink PVR_I_WANT_A_BROKEN_VULKAN_DRIVER=1 GSK_RENDERER=vulkan WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128"
else
  EXTRA="LIBGL_ALWAYS_SOFTWARE=1 QT_QUICK_BACKEND=software"
fi
# shellcheck disable=SC2086
setpriv --reuid=1000 --regid=1000 --init-groups env -u WAYLAND_DISPLAY \
  XDG_RUNTIME_DIR=/run/user/1000 HOME=/home/tablet USER=tablet LOGNAME=tablet SHELL=/bin/bash \
  DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus XDG_DATA_DIRS=/usr/local/share:/usr/share \
  XDG_VTNR=2 XDG_SEAT=seat0 XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=labwc \
  XDG_CONFIG_HOME=/tmp/labwc-test-config \
  LIBSEAT_BACKEND=seatd \
  WLR_BACKEND=drm WLR_RENDERER="$R" WLR_DRM_DEVICES=/dev/dri/card0 WLR_SCENE_DISABLE_DIRECT_SCANOUT=1 \
  $EXTRA PATH=/usr/local/bin:/usr/bin \
  labwc -m >>"$LOG" 2>&1 &
L=$!
echo "labwc_pid=$L" >>"$LOG"

NEWDISP=
for _ in $(seq 1 40); do
  for s in /run/user/1000/wayland-*; do
    [ -S "$s" ] || continue
    b=$(basename "$s")
    [ "$b" = wayland-0 ] && continue
    NEWDISP=$b
  done
  [ -n "$NEWDISP" ] && break
  sleep 0.5
done
echo "new_display=$NEWDISP" >>"$LOG"
if [ -z "$NEWDISP" ]; then
  echo "status=no-display" >>"$LOG"
  exit 1
fi

for _ in $(seq 1 60); do
  pgrep -x waybar >/dev/null && pgrep -x foot >/dev/null && break
  sleep 0.5
done
for _ in $(seq 1 20); do
  tmux_as_tablet has-session -t main 2>/dev/null && break
  sleep 0.5
done
sleep 4
echo "--- tmux sessions ---" >>"$LOG"
tmux_as_tablet list-sessions >>"$LOG" 2>&1 || true
echo "--- tmux panes ---" >>"$LOG"
tmux_as_tablet list-panes -a -F '#{session_name} #{pane_id} #{pane_current_command} #{pane_width}x#{pane_height}' >>"$LOG" 2>&1 || true
echo "--- tmux capture ---" >>"$LOG"
tmux_as_tablet capture-pane -p -t main >>"$LOG" 2>&1 || true
echo "--- end tmux ---" >>"$LOG"

# Show the OSK once via SIGUSR2, the same path the KBD button uses. Record the
# visible state so the first KBD tap hides it instead of re-showing it.
KBD=$(cat "$DIR/wvkbd-vt2.pid" 2>/dev/null || true)
if [ -n "${KBD:-}" ] && kill -0 "$KBD" 2>/dev/null; then
  kill -USR2 "$KBD" 2>/dev/null || true
  : >"$DIR/wvkbd-visible"
  chown 1000:1000 "$DIR/wvkbd-visible" 2>/dev/null || true
  echo 1 >"$DIR/wvkbd-visible"
  echo "kbd_shown=1 pid=$KBD" >>"$LOG"
  sleep 1
else
  echo "kbd_shown=0 pid=${KBD:-none}" >>"$LOG"
fi

shot() {
  setpriv --reuid=1000 --regid=1000 --init-groups env \
    XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY="$NEWDISP" \
    grim "$1" >>"$LOG" 2>&1 || true
}
shot "$SHOT1"
echo "shot1=$(date +%s.%N)" >>"$LOG"

if [ "$MODE" = touch ]; then
  # Interactive touch check: keep VT2 up until a real BTN_TOUCH event arrives
  # (or HOLD seconds pass), with evtest as the evidence log.
  tmux_as_tablet send-keys -t main "echo 'TOUCH TEST: tap KBD or type on the keyboard'" Enter
  TOUCHLOG="$DIR/touch-events.log"
  : >"$TOUCHLOG"
  stdbuf -oL evtest /dev/input/event2 >"$TOUCHLOG" 2>&1 &
  EV=$!
  echo "touch_wait_start=$(date +%s.%N)" >>"$LOG"
  TOUCH=0
  i=0
  while [ "$i" -lt "$HOLD" ]; do
    if grep -q 'BTN_TOUCH.*value 1' "$TOUCHLOG" 2>/dev/null; then
      TOUCH=1
      break
    fi
    sleep 1
    i=$((i+1))
  done
  [ "$TOUCH" = 1 ] && sleep 3
  kill "$EV" 2>/dev/null || true
  wait "$EV" 2>/dev/null || true
  echo "touch_seen=$TOUCH touch_downs=$(grep -c 'BTN_TOUCH.*value 1' "$TOUCHLOG" 2>/dev/null || echo 0)" >>"$LOG"
  echo "kbd_state=$(cat "$DIR/wvkbd-visible" 2>/dev/null || echo missing)" >>"$LOG"
  echo "touch_tail:" >>"$LOG"
  tail -20 "$TOUCHLOG" >>"$LOG" 2>/dev/null || true
else
  # Prove the terminal accepts keyboard input on this VT2 session. This is not
  # a touch test; the screenshot above is the OSK-visible evidence.
  WTYPE_TEXT="echo OSK-OK-$(date +%H%M%S)"
  setpriv --reuid=1000 --regid=1000 --init-groups env \
    XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY="$NEWDISP" \
    wtype "$WTYPE_TEXT" >>"$LOG" 2>&1 || true
  setpriv --reuid=1000 --regid=1000 --init-groups env \
    XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY="$NEWDISP" \
    wtype -k Return >>"$LOG" 2>&1 || true
  sleep 2
  echo "typed=$WTYPE_TEXT" >>"$LOG"
  echo "--- tmux pane after typing ---" >>"$LOG"
  tmux_as_tablet capture-pane -p -t main >>"$LOG" 2>&1 || true
  sleep "$HOLD"
fi
shot "$SHOT2"
echo "shot2=$(date +%s.%N)" >>"$LOG"
ps -o pid,etime,pcpu,rss,args -C labwc,waybar,foot,wvkbd,mako >>"$LOG" 2>&1 || true
sleep 1
EOS
sed -i -e "s/__R__/$R/" -e "s/__HOLD__/$HOLD/" -e "s/__MODE__/$MODE/" -e "s/__RUNID__/$RUNID/" "$REMOTE"
sh -n "$REMOTE" || { echo "remote script syntax error" >&2; exit 2; }
"${SSH[@]}" 'cat > /tmp/vt2desktop.sh && chmod +x /tmp/vt2desktop.sh' <"$REMOTE"

# Free any stale VT2 holder before openvt; VT1 is untouched.
# SSH already runs as tablet, so do not wrap this in setpriv.
"${SSH[@]}" 'tmux -L minimal kill-server 2>/dev/null || true; pkill -u 1000 -f "tmux -L minimal" 2>/dev/null || true'
echo "== run VT2 minimal desktop ($R) for ${HOLD}s =="
OUT=$( { printf '%s\n' "$PASS"; } | "${SSH[@]}" "sudo -S openvt -c 2 -s -w -- /tmp/vt2desktop.sh 2>&1; echo rc=\$?" 2>&1 )
RC=$(printf '%s\n' "$OUT" | sed -n 's/^rc=//p' | tail -1)
printf '%s\n' "$OUT" | tail -6
if [ "$RC" = 7 ]; then
  echo "VT2 still in use; no test artifacts imported" >&2
  exit 3
fi

# Fetch only this run's uniquely named artifacts.
"${SSH[@]}" "cat '$REMOTE_LOG' 2>/dev/null" >"$LOG" 2>/dev/null || true
"${SSH[@]}" "cat '$REMOTE_SHOT1' 2>/dev/null" >"$SHOT1" 2>/dev/null || true
"${SSH[@]}" "cat '$REMOTE_SHOT2' 2>/dev/null" >"$SHOT2" 2>/dev/null || true
[ -s "$SHOT1" ] || rm -f "$SHOT1"
[ -s "$SHOT2" ] || rm -f "$SHOT2"
if [ "$MODE" = touch ]; then
  TOUCHLOG_LOCAL="$ROOT/logs/touch-events-$STAMP.log"
  "${SSH[@]}" 'cat /tmp/ipad-work/touch-events.log 2>/dev/null' >"$TOUCHLOG_LOCAL" 2>/dev/null || true
  echo "== touch events =="; grep -E 'BTN_TOUCH.*value|ABS_MT_TRACKING_ID|EV_KEY' "$TOUCHLOG_LOCAL" 2>/dev/null | tail -12 || echo none
fi

echo "== log =="; tail -40 "$LOG" 2>/dev/null || true
echo "== screenshots =="; ls -lh "$SHOT1" "$SHOT2" 2>/dev/null || echo none
if "${SSH[@]}" "test -f '$REMOTE_DONE'" 2>/dev/null; then
  echo "== result: run $RUNID completed =="
else
  echo "== result: run $RUNID incomplete (openvt rc=$RC) ==" >&2
fi
echo "== VT1 intact =="
"${SSH[@]}" 'cat /sys/class/tty/tty0/active; ps -o pid,state,etime,args -C labwc,qs' 2>&1 | tail -6
[ "$RC" = 0 ] || [ "$RC" = 8 ]
