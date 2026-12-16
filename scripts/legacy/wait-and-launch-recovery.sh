#!/usr/bin/env bash
# Wait for DFU, cold-boot the installed Omarchy system once over ibss, then
# verify sudo and finish the remote-work package setup. Does NOT retry launches.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
LOG="$ROOT/logs/wait-and-launch.log"
ORCH="$ROOT/scripts/core/orchard-stable.sh"
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
PASS=$(cat "$ROOT/secrets/password.txt")
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no -o ConnectTimeout=5 tablet@172.16.42.1)
mkdir -p "$ROOT/logs"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }
usb_installed() { case "$(usb)" in 1014|4145) return 0 ;; *) return 1 ;; esac; }
check_ssh() { "${SSH[@]}" 'true' >/dev/null 2>&1; }
: >"$LOG"

log "waiting for DFU (1227); do the Power+Home cold reset now"
for _ in $(seq 1 1800); do
  [ "$(usb)" = "1227" ] && break
  sleep 1
done
if [ "$(usb)" != "1227" ]; then
  log "timeout: no DFU"
  exit 1
fi

log "DFU detected; cold-booting installed system via ibss (single attempt)"
timeout 420 "$ORCH" launch --ibss --wait 300 --busy-cpu --log "$ROOT/logs/launch-ibss.log" >>"$LOG" 2>&1
log "launch exited $?"

for i in $(seq 1 180); do
  if usb_installed && check_ssh; then
    log "installed system SSH up after ${i}s (usb=$(usb))"
    break
  fi
  sleep 1
done
if ! check_ssh; then
  log "installed system not reachable; usb=$(usb) (no retry)"
  exit 1
fi

"${SSH[@]}" 'uname -a; uptime; free -m | head -3; echo "== gpu =="; ls -l /dev/dri 2>&1; journalctl -t omarchy-gpu-probe -n 3 --no-pager 2>&1; echo "== session =="; pgrep -a labwc; pgrep -a qs; echo "== power =="; for d in /sys/class/power_supply/*; do [ -d "$d" ] || continue; printf "%s capacity=" "$(basename "$d")"; cat "$d/capacity" 2>/dev/null; printf " status="; cat "$d/status" 2>/dev/null; printf " current="; cat "$d/current_now" 2>/dev/null; done' >>"$LOG" 2>&1 || true

CAP=$("${SSH[@]}" 'cat /sys/class/power_supply/battery/capacity 2>/dev/null' 2>/dev/null || echo 0)
CAP=${CAP:-0}
if [ "$CAP" -lt 20 ]; then
  log "battery ${CAP}% < 20%; stopping before package work (charge with a wall charger)"
  exit 1
fi

if printf '%s\n' "$PASS" | "${SSH[@]}" 'sudo -S -k id' >>"$LOG" 2>&1; then
  log "sudo password is correct"
  printf '%s\n' "$PASS" | "${SSH[@]}" "sudo -S sh -c 'ip route add default via 172.16.42.2 dev usb0 2>/dev/null || true; echo nameserver 1.1.1.1 > /etc/resolv.conf; echo nameserver 8.8.8.8 >> /etc/resolv.conf'" >>"$LOG" 2>&1 || true
  if ! "${SSH[@]}" 'command -v ssh >/dev/null 2>&1 && command -v tmux >/dev/null 2>&1 && command -v mosh >/dev/null 2>&1' >/dev/null 2>&1; then
    log "installing remote-work packages"
    { printf '%s\n' "$PASS"; cat "$ROOT/scripts/recovery/post-recovery.sh"; } | \
      "${SSH[@]}" 'sudo -S bash -s' >>"$LOG" 2>&1
    log "post-recovery exited $?"
  else
    log "ssh/tmux/mosh already present"
  fi
  log "done"
  exit 0
fi
log "sudo password failed (no retry)"
exit 1
