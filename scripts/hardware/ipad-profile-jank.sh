#!/usr/bin/env bash
# E1 baseline profiling for the iPad Air 1 (goal.md).
# Read-only: no package install, no compositor/qs restart, no DFU.
# Usage: scripts/hardware/ipad-profile-jank.sh [host]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/logs/profile-jank-$STAMP.log"
mkdir -p "$ROOT/logs"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

HOST="${1:-${IPAD_HOST:-}}"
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
  log "iPad unreachable (Wi-Fi/USB); nothing to profile"
  exit 1
fi
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
log "host=$HOST log=$LOG"

run() {
  log "===== $1 ====="
  shift
  "${SSH[@]}" "$@" >>"$LOG" 2>&1 || log "(command failed)"
}

run "identity/power" 'uname -a; uptime; cat /proc/cmdline; for f in capacity status current_now voltage_now temp health cycle_count; do printf "%s=" "$f"; cat /sys/class/power_supply/battery/$f 2>/dev/null; done; for f in online input_current_limit usb_type; do printf "lightning_%s=" "$f"; cat /sys/class/power_supply/lightning/$f 2>/dev/null; done'

run "memory/psi" 'free -m; echo ---; swapon --show; echo ---; cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io; echo ---; vmstat 1 5'

run "processes" 'ps -eo pid,etime,pcpu,rss,comm --sort=-rss | head -18; echo ---; ps -o pid,etime,pcpu,rss,args -C qs,labwc 2>/dev/null'

run "qs cpu 5s" 'p=$(pgrep -x qs || true); if [ -n "$p" ]; then u1=$(awk "{print \$14}" /proc/$p/stat); s1=$(awk "{print \$15}" /proc/$p/stat); hz=$(getconf CLK_TCK 2>/dev/null || echo 100); sleep 5; u2=$(awk "{print \$14}" /proc/$p/stat); s2=$(awk "{print \$15}" /proc/$p/stat); echo "qs_5s=$(( (u2+s2-u1-s1)*100/(hz*5) ))%"; else echo "qs not running"; fi'

run "qs threads" 'p=$(pgrep -x qs || true); [ -n "$p" ] && top -H -b -n1 -p "$p" | head -18 || true'

run "gpu/kernel" 'dmesg | grep -iE "powervr|gpu.*fault|fault.*gpu|hang|reset|thermal|throttl" | tail -30; echo ---; journalctl -t omarchy-gpu-probe -n 6 --no-pager 2>/dev/null'

run "thermal/cpu" 'for z in /sys/class/thermal/thermal_zone*; do echo "$z=$(cat $z/temp 2>/dev/null)"; done; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null'

run "display" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; command -v wlr-randr >/dev/null && wlr-randr | head -14 || echo no_wlr_randr'

run "qs log" 'tail -30 /run/user/1000/omarchy-shell.log 2>/dev/null || true'

log "done: $LOG"
