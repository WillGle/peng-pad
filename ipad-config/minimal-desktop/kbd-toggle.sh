#!/bin/sh
# Toggle the VT2 wvkbd instance. The PID file is written by the VT2 autostart.
PIDFILE=/tmp/ipad-work/wvkbd-vt2.pid
STATEFILE=/tmp/ipad-work/wvkbd-visible
pid=$(cat "$PIDFILE" 2>/dev/null || true)
[ -n "$pid" ] || exit 1
kill -0 "$pid" 2>/dev/null || exit 1
if [ "$(cat "$STATEFILE" 2>/dev/null)" = "1" ]; then
  kill -USR1 "$pid" 2>/dev/null || true
  echo 0 >"$STATEFILE"
else
  kill -USR2 "$pid" 2>/dev/null || true
  echo 1 >"$STATEFILE"
fi
