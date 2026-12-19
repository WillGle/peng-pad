#!/bin/bash
# Short, instrumented CPU/RAM/storage check for iPad Air 1. Run as tablet.
# CPU: SHA-256 of a fixed 32 MiB buffer, compared with a known hash.
# RAM: allocate 128 MiB, fill/verify a pattern (tests free RAM, not all RAM).
# Storage: write 128 MiB pattern, fsync, read back, compare SHA-256.
set -uo pipefail

STAMP=$(date +%Y%m%d-%H%M%S)
LOG="/home/tablet/hwcheck-stress-$STAMP.log"
MON="/tmp/hwmon-$STAMP.log"
CPU="/tmp/cpu_verify-$STAMP.py"
RAM="/tmp/ram_verify-$STAMP.py"
TMPFILE="/home/tablet/hwtest-$STAMP.bin"
EXPECT_CPU="b1ef2080b7d65133586bd09a53db3aa0839754e9e256e7958f953604ebcc5783"
FAIL=0

exec > >(tee -a "$LOG") 2>&1
section() { printf '\n===== %s =====\n' "$*"; }
snapshot() {
  date -Is
  echo "-- mem --"; free -m
  echo "-- swap --"; swapon --show 2>&1
  echo "-- freq/thermal --"
  for c in /sys/devices/system/cpu/cpu[0-9]*; do
    printf '%s %s\n' "$(basename "$c")" "$(cat "$c/cpufreq/scaling_cur_freq" 2>/dev/null)"
  done
  cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null | sed 's/^/battery_temp_mC=/'
  echo "-- battery --"
  for f in capacity voltage_now current_now temp status; do
    printf '%s=%s\n' "$f" "$(cat "/sys/class/power_supply/battery/$f" 2>/dev/null)"
  done
  echo "-- dmesg errors --"
  dmesg 2>/dev/null | grep -cE 'I/O error|apple-z2.*resetting|rcu:.*stall|Oops|panic|kernel BUG' || true
}

monitor() {
  : >"$MON"
  while [ ! -e "/tmp/hwmon-stop-$STAMP" ]; do
    {
      printf '%s ' "$(date +%s)"
      printf 'f0=%s ' "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null)"
      printf 'f1=%s ' "$(cat /sys/devices/system/cpu/cpu1/cpufreq/scaling_cur_freq 2>/dev/null)"
      printf 'bt=%s ' "$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)"
      printf 'cap=%s ' "$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)"
      printf 'cur=%s ' "$(cat /sys/class/power_supply/battery/current_now 2>/dev/null)"
      printf 'volt=%s ' "$(cat /sys/class/power_supply/battery/voltage_now 2>/dev/null)"
      printf 'free=%s ' "$(awk '/MemFree/{print $2}' /proc/meminfo)"
      printf 'avail=%s ' "$(awk '/MemAvailable/{print $2}' /proc/meminfo)"
      printf 'load=%s ' "$(cut -d' ' -f1-3 /proc/loadavg)"
      printf 'errs=%s\n' "$(dmesg 2>/dev/null | grep -cE 'I/O error|apple-z2.*resetting|rcu:.*stall|Oops|panic|kernel BUG')"
    } >>"$MON"
    sleep 2
  done
}

cleanup() {
  touch "/tmp/hwmon-stop-$STAMP"
  [ -n "${MONPID:-}" ] && kill "$MONPID" 2>/dev/null || true
  rm -f "$TMPFILE" "$CPU" "$RAM" "/tmp/hwmon-stop-$STAMP"
}
trap cleanup EXIT

section "start"
snapshot
monitor &
MONPID=$!
sleep 1

section "CPU verify (60 s, 2 cores)"
cat >"$CPU" <<'PY'
import hashlib, sys, time
N = 32 * 1024 * 1024
EXPECT = "b1ef2080b7d65133586bd09a53db3aa0839754e9e256e7958f953604ebcc5783"
buf = bytes((i * 31 + 7) & 0xff for i in range(N))
for i in range(10):
    h = hashlib.sha256(buf).hexdigest()
    if h != EXPECT:
        print("CPU MISMATCH", i, h, flush=True)
        sys.exit(2)
print("CPU OK", flush=True)
PY
END=$((SECONDS + 60))
ROUND=0
while [ "$SECONDS" -lt "$END" ]; do
  ROUND=$((ROUND + 1))
  echo "-- cpu round $ROUND --"
  (python3 "$CPU") & P1=$!
  (python3 "$CPU") & P2=$!
  wait "$P1"; R1=$?
  wait "$P2"; R2=$?
  if [ "$R1" -ne 0 ] || [ "$R2" -ne 0 ]; then
    echo "CPU FAIL round=$ROUND rc=$R1/$R2"
    FAIL=1
    break
  fi
  CAP=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null || echo 100)
  TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0)
  if [ "$CAP" -lt 20 ] || [ "$TEMP" -gt 45000 ]; then
    echo "STOP safety: capacity=$CAP temp=$TEMP"
    break
  fi
done

section "RAM verify (128 MiB x2)"
cat >"$RAM" <<'PY'
import mmap, sys
SIZE = 128 * 1024 * 1024
CHUNK = 1024 * 1024
pat = bytes((i * 17 + 3) & 0xff for i in range(CHUNK))
for p in range(2):
    m = mmap.mmap(-1, SIZE)
    try:
        mv = memoryview(m)
        for off in range(0, SIZE, CHUNK):
            mv[off:off + CHUNK] = pat
        for off in range(0, SIZE, CHUNK):
            if bytes(mv[off:off + CHUNK]) != pat:
                print("RAM MISMATCH pass", p, "offset", off, flush=True)
                sys.exit(2)
        print("RAM pass", p, "OK", flush=True)
    finally:
        mv.release()
        m.close()
PY
timeout 180 python3 "$RAM" || { echo "RAM FAIL"; FAIL=1; }

section "storage write/read verify (128 MiB)"
timeout 300 python3 - "$TMPFILE" <<'PY'
import hashlib, os, sys, time
path = sys.argv[1]
SIZE = 128 * 1024 * 1024
CHUNK = 1024 * 1024
pat = bytes((i * 13 + 5) & 0xff for i in range(CHUNK))
h = hashlib.sha256()
t = time.time()
with open(path, "wb") as f:
    for _ in range(SIZE // CHUNK):
        f.write(pat)
        h.update(pat)
    f.flush()
    os.fsync(f.fileno())
write_s = time.time() - t
expect = h.hexdigest()
h2 = hashlib.sha256()
t = time.time()
with open(path, "rb") as f:
    while True:
        b = f.read(CHUNK)
        if not b:
            break
        h2.update(b)
read_s = time.time() - t
print("storage write_s=%.2f read_s=%.2f" % (write_s, read_s))
print("storage", "OK" if h2.hexdigest() == expect else "MISMATCH", expect)
os.unlink(path)
sys.exit(0 if h2.hexdigest() == expect else 2)
PY
SRC=$?
[ "$SRC" -ne 0 ] && { echo "STORAGE FAIL rc=$SRC"; FAIL=1; }

section "after"
sleep 2
snapshot
touch "/tmp/hwmon-stop-$STAMP"
sleep 1
section "monitor summary"
if [ -s "$MON" ]; then
  echo "samples=$(wc -l <"$MON")"
  echo "first: $(head -1 "$MON")"
  echo "last:  $(tail -1 "$MON")"
  echo "max battery temp: $(awk '{for(i=1;i<=NF;i++) if($i ~ /^bt=/){sub("bt=","",$i); if($i+0>m) m=$i+0}} END{print m}' "$MON")"
  echo "min cpu0 freq: $(awk '{for(i=1;i<=NF;i++) if($i ~ /^f0=/){sub("f0=","",$i); if(m==""||$i+0<m) m=$i+0}} END{print m}' "$MON")"
  echo "min cpu1 freq: $(awk '{for(i=1;i<=NF;i++) if($i ~ /^f1=/){sub("f1=","",$i); if(m==""||$i+0<m) m=$i+0}} END{print m}' "$MON")"
  echo "max load1: $(awk '{for(i=1;i<=NF;i++) if($i ~ /^load=/){sub("load=","",$i); if($i+0>m) m=$i+0}} END{print m}' "$MON")"
else
  echo "no monitor samples"
fi

section "result"
if [ "$FAIL" -eq 0 ]; then echo "PASS (no mismatch / no fatal error observed)"; else echo "FAIL (see above)"; fi
echo "log=$LOG"
date -Is
