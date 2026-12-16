#!/usr/bin/env bash
# Read-only inventory of the iPad's current Orchard/Omarchy stack, for planning
# a replacement userland while keeping the Orchard boot chain (DFU -> m1n1).
# Usage: scripts/hardware/ipad-inventory.sh [host]
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
STAMP=$(date +%Y%m%d-%H%M%S)
LOG="$ROOT/logs/inventory-$STAMP.log"
mkdir -p "$ROOT/logs"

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
  echo "iPad unreachable (Wi-Fi/USB)" >&2
  exit 1
fi
SSH=(ssh -F /dev/null -i "$KEY" -o UserKnownHostsFile=/dev/null \
  -o StrictHostKeyChecking=no -o ConnectTimeout=5 "tablet@$HOST")
log() { printf '\n===== %s =====\n' "$*" | tee -a "$LOG"; }
run() { log "$1"; shift; "${SSH[@]}" "$@" >>"$LOG" 2>&1 || printf '(failed)\n' >>"$LOG"; }

log "host=$HOST stamp=$STAMP"
run "identity" 'uname -a; echo ---; cat /proc/cmdline; echo ---; uptime; echo ---; cat /etc/os-release 2>/dev/null; echo ---; hostnamectl 2>/dev/null'
run "cpu/memory" 'lscpu 2>/dev/null | head -30; echo ---; free -m; echo ---; swapon --show; echo ---; zramctl 2>/dev/null; echo ---; cat /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io'
run "storage" 'lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS; echo ---; df -hT / /boot /home 2>/dev/null; echo ---; du -sh /usr /home /var /opt 2>/dev/null'
run "display" 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; wlr-randr 2>&1; echo ---; cat /sys/class/drm/card*/status 2>/dev/null; echo ---; for b in /sys/class/backlight/*; do echo "$b=$(cat $b/brightness 2>/dev/null)/$(cat $b/max_brightness 2>/dev/null) bl_power=$(cat $b/bl_power 2>/dev/null)"; done'
run "gpu" 'dmesg | grep -iE "powervr|gpu.*(fault|hang|reset)|MISC_ACG" | tail -20; echo ---; journalctl -t omarchy-gpu-probe -n 5 --no-pager 2>/dev/null; echo ---; vulkaninfo --summary 2>&1 | grep -iE "GPU|driver|apiVersion|deviceName" | head -20; echo ---; ls -l /dev/dri 2>/dev/null'
run "modules" 'lsmod | head -50; echo ---; for m in powervr apple-z2 brcmfmac brcmutil cfg80211; do echo "## $m"; modinfo "$m" 2>/dev/null | grep -E "^(filename|description|license|depends|firmware):" | head -10; done'
run "input" 'for e in /sys/class/input/event*; do printf "%s " "$e"; cat "$e/device/name" 2>/dev/null; done; echo ---; grep -E "apple-z2|apple-pmic|powervr|brcm|dwc2|tristar" /proc/interrupts 2>/dev/null | head -20; echo ---; ls -l /dev/input/event* 2>/dev/null'
run "power" 'for f in capacity status current_now voltage_now temp health cycle_count; do printf "battery_%s=" "$f"; cat /sys/class/power_supply/battery/$f 2>/dev/null; done; for f in online current_max input_current_limit usb_type; do printf "lightning_%s=" "$f"; cat /sys/class/power_supply/lightning/$f 2>/dev/null; done; echo ---; systemctl status omarchy-powerd --no-pager 2>/dev/null | head -12'
run "thermal" 'for z in /sys/class/thermal/thermal_zone*; do printf "%s=%s " "$z" "$(cat $z/temp 2>/dev/null)"; done; echo; for c in /sys/devices/system/cpu/cpu*/cpufreq; do echo "$c governor=$(cat $c/scaling_governor 2>/dev/null) cur=$(cat $c/scaling_cur_freq 2>/dev/null)"; done | head -6'
run "network" 'nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null; echo ---; ip -brief addr 2>/dev/null; echo ---; iw dev 2>/dev/null | head -20; echo ---; lsusb 2>/dev/null | head -20'
run "audio/bluetooth" 'wpctl status 2>/dev/null | head -40; echo ---; aplay -l 2>/dev/null | head -20; echo ---; bluetoothctl show 2>/dev/null | head -20'
run "services" 'systemctl list-units --type=service --state=running --no-pager --no-legend 2>/dev/null | head -50; echo ---; systemctl --user list-units --type=service --state=running --no-pager --no-legend 2>/dev/null | head -40'
run "boot-time" 'systemd-analyze 2>/dev/null; echo ---; systemd-analyze blame 2>/dev/null | head -20; echo ---; systemd-analyze critical-chain 2>/dev/null | head -25'
run "processes" 'ps -eo pid,ppid,etime,pcpu,rss,comm,args --sort=-rss | head -25'
run "packages" 'pacman -Q 2>/dev/null | wc -l; echo ---; pacman -Q 2>/dev/null | grep -E "^(linux|linux-firmware|mesa|labwc|quickshell|omarchy|greetd|seatd|networkmanager|pipewire|wireplumber|bluez|wvkbd|foot|firefox|qt6|wayland|wlroots|alsa|sof|u-boot|m1n1)" | sort; echo ---; du -sh /usr/lib/firmware /usr/lib/modules 2>/dev/null'
run "integration-scripts" 'ls -1 /usr/libexec/arch-ipad-* /usr/libexec/omarchy-* /usr/bin/omarchy-* 2>/dev/null | head -80; echo ---; ls -1 /usr/share/omarchy/trials 2>/dev/null | head -30'
run "config" 'sed -n "1,120p" /etc/greetd/config.toml 2>/dev/null; echo ---; sed -n "1,80p" /home/tablet/.config/labwc/autostart 2>/dev/null; echo ---; sed -n "1,40p" /etc/pam.d/omarchy-lock-password 2>/dev/null; echo ---; ls -l /etc/orchard/pin 2>/dev/null; echo ---; cat /home/tablet/.config/omarchy-ipad/shell.json 2>/dev/null'

echo "inventory: $LOG"
