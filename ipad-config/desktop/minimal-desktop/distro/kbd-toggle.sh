#!/bin/sh
# Run the keyboard only while it is visible.
set -eu
runtime="${XDG_RUNTIME_DIR:?}/ipad-work-${WAYLAND_DISPLAY:?}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
mkdir -p "$runtime" "$state"
exec 9>"$runtime/keyboard.lock"
flock 9

pid=$(cat "$runtime/keyboard.pid" 2>/dev/null || true)
case "$pid" in
  ''|*[!0-9]*) ;;
  *)
    if [ "$(cat "/proc/$pid/comm" 2>/dev/null || true)" = wvkbd-mobintl ]; then
      kill "$pid"
      rm -f "$runtime/keyboard.pid"
      exit
    fi
    ;;
esac

if command -v wvkbd-mobintl >/dev/null; then
  wvkbd-mobintl \
    -H 270 -L 220 --bg 142620 --fg 203b31 --fg-sp 2b5147 --press 8bcbb1 --press-sp 8bcbb1 \
    --text dfede5 --text-sp f0faf4 >"$state/wvkbd.log" 2>&1 9>&- &
  echo "$!" >"$runtime/keyboard.pid"
fi
