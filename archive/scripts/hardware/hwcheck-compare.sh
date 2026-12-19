#!/bin/sh
# Compare desktop load: omactivity -> Firefox -> Quickshell.
# Read-only except stopping those three user processes for the test.
set -u
export XDG_RUNTIME_DIR=/run/user/1000
export WAYLAND_DISPLAY=wayland-0
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus

section() { printf '\n===== %s =====\n' "$*"; }
snap() {
  free -m
  swapon --show 2>&1
  zramctl 2>&1 | tail -2
  echo "-- top --"
  ps -eo pid,stat,pcpu,rss,comm --sort=-rss 2>&1 | head -10
  echo "-- vmstat --"
  vmstat 1 2 2>&1 | tail -2
  echo "-- touch resets --"
  dmesg 2>/dev/null | grep -c 'apple-z2.*resetting the controller' || true
}

section "before"
snap

section "stop omactivity"
pkill -x omactivity 2>/dev/null || true
sleep 6
pgrep -a omactivity || echo "omactivity stopped"
snap

section "stop firefox"
pkill -x firefox-bin 2>/dev/null || true
sleep 6
pgrep -a firefox || echo "firefox stopped"
snap

section "stop qs"
pkill -x qs 2>/dev/null || true
sleep 8
pgrep -a qs || echo "qs stopped"
snap

section "done"
date -Is
