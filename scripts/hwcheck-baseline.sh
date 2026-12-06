#!/bin/sh
# Read-only baseline for iPad Air 1 (j71). Run as tablet over SSH.
# Some kernel/journal reads may fail without root; that is recorded, not fatal.
set -u

section() { printf '\n===== %s =====\n' "$*"; }
read_file() { [ -r "$1" ] && cat "$1" 2>&1 || echo "unreadable: $1"; }

section "date / uptime"
date -Is
uptime

section "kernel / os"
uname -a
read_file /proc/cmdline
read_file /etc/os-release

section "cpu"
grep -E '^(processor|model name|BogoMIPS|Features|CPU part|CPU variant|CPU revision)' /proc/cpuinfo 2>/dev/null
for c in /sys/devices/system/cpu/cpu[0-9]*; do
  [ -d "$c" ] || continue
  printf '%s online=%s governor=%s freq=%s max=%s\n' \
    "$(basename "$c")" \
    "$(cat "$c/online" 2>/dev/null || echo -)" \
    "$(cat "$c/cpufreq/scaling_governor" 2>/dev/null || echo -)" \
    "$(cat "$c/cpufreq/scaling_cur_freq" 2>/dev/null || echo -)" \
    "$(cat "$c/cpufreq/cpuinfo_max_freq" 2>/dev/null || echo -)"
done
echo "-- thermal --"
for z in /sys/class/thermal/thermal_zone*; do
  [ -e "$z" ] || continue
  printf '%s type=%s temp=%s\n' "$z" "$(cat "$z/type" 2>/dev/null)" "$(cat "$z/temp" 2>/dev/null)"
done
echo "-- cooling --"
for c in /sys/class/thermal/cooling_device*; do
  [ -e "$c" ] || continue
  printf '%s type=%s cur=%s max=%s\n' "$c" "$(cat "$c/type" 2>/dev/null)" "$(cat "$c/cur_state" 2>/dev/null)" "$(cat "$c/max_state" 2>/dev/null)"
done

section "memory / swap / pressure"
free -m
echo "-- meminfo --"
grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree|Dirty|Writeback|AnonPages|Mapped|Shmem|Slab|SReclaimable|SUnreclaim|KernelStack|PageTables|Committed_AS|CommitLimit)' /proc/meminfo
echo "-- swap --"
swapon --show 2>&1
zramctl 2>&1
echo "-- pressure --"
for f in /proc/pressure/cpu /proc/pressure/memory /proc/pressure/io; do echo "$f"; cat "$f" 2>&1; done

section "storage"
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS 2>&1
df -hT 2>&1
mount | grep -E 'asp0n1|/boot| / ' 2>&1
echo "-- sysfs block --"
for b in /sys/block/asp0n1; do
  [ -e "$b" ] || continue
  echo "$b"
  for f in size ro removable model; do [ -r "$b/$f" ] && printf '  %s=%s\n' "$f" "$(cat "$b/$f")"; done
done
echo "-- io --"
cat /proc/diskstats 2>/dev/null | grep -E 'asp0n1|mmcblk|nvme' || true

section "display / gpu"
cat /sys/class/graphics/fb0/virtual_size /sys/class/graphics/fb0/stride /sys/class/graphics/fb0/bits_per_pixel 2>&1
cat /sys/class/graphics/fb0/modes 2>&1 | head -5
ls -la /dev/dri 2>&1
cat /sys/class/drm/card0/device/uevent 2>&1
for m in /sys/module/powervr /sys/module/drm; do [ -d "$m" ] && echo "$m exists"; done
dmesg 2>/dev/null | grep -iE 'powervr|simple-framebuffer|drm|fb0' | tail -15 || echo "dmesg unreadable"

section "input / touch"
cat /proc/bus/input/devices 2>&1
command -v libinput >/dev/null 2>&1 && libinput list-devices 2>&1 | head -80 || echo "libinput not installed"
dmesg 2>/dev/null | grep -iE 'apple-z2|touch|spi0.0' | tail -15 || true

section "network"
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>&1
ip -br addr 2>&1
ip route 2>&1
cat /etc/resolv.conf 2>&1
echo "-- wifi --"
command -v iw >/dev/null 2>&1 && iw dev 2>&1 | head -20 || true

section "bluetooth"
command -v bluetoothctl >/dev/null 2>&1 && bluetoothctl show 2>&1 | head -25 || echo "bluetoothctl missing"

section "audio"
command -v wpctl >/dev/null 2>&1 && wpctl status 2>&1 | head -60 || echo "wpctl missing"
command -v aplay >/dev/null 2>&1 && aplay -l 2>&1 || echo "aplay missing"
command -v arecord >/dev/null 2>&1 && arecord -l 2>&1 || echo "arecord missing"

section "power / battery / charging"
command -v upower >/dev/null 2>&1 && upower -e 2>&1 || true
for p in /sys/class/power_supply/*; do
  [ -e "$p" ] || continue
  echo "-- $p --"
  for f in type status present capacity voltage_now current_now power_now temp health cycle_count charge_full charge_now; do
    [ -r "$p/$f" ] && printf '%s=%s\n' "$f" "$(cat "$p/$f")"
  done
done
for b in /sys/class/power_supply/*; do
  [ -e "$b" ] || continue
  command -v upower >/dev/null 2>&1 && upower -i "$b" 2>&1 | head -30
done

section "processes"
ps -eo pid,ppid,stat,pcpu,rss,etime,comm,args --sort=-rss 2>&1 | head -35
echo "-- qs --"; pgrep -a qs 2>&1 || true
echo "-- firefox --"; pgrep -a firefox 2>&1 || true
echo "-- labwc --"; pgrep -a labwc 2>&1 || true

section "vmstat"
vmstat 1 5 2>&1

section "dmesg tail"
dmesg 2>&1 | tail -50

section "journal errors"
journalctl -p err -b --no-pager 2>&1 | tail -40

section "failed units"
echo "-- system --"
system_failed=$(systemctl --failed --no-legend --no-pager 2>&1 || true)
if [ -n "$system_failed" ]; then printf '%s\n' "$system_failed"; else echo "0 failed units"; fi
echo "-- user --"
user_failed=$(systemctl --user --failed --no-legend --no-pager 2>&1 || true)
if [ -n "$user_failed" ]; then printf '%s\n' "$user_failed"; else echo "0 failed units (or no user manager)"; fi

section "done"
date -Is
