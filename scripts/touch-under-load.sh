#!/bin/bash
# Touch under CPU load: two CPU-bound Python processes for 60 s while the
# touch probe reads /dev/input/event2. Reports new apple-z2 resets.
set -uo pipefail

before=$(dmesg 2>/dev/null | grep -c 'apple-z2.*resetting the controller' || true)
echo "reset_before=$before"
echo "battery_before=$(cat /sys/class/power_supply/battery/capacity) temp_before=$(cat /sys/class/thermal/thermal_zone0/temp)"

python3 - <<'PY' &
import hashlib, time
buf = bytes((i * 31 + 7) & 0xff for i in range(16 * 1024 * 1024))
end = time.time() + 60
n = 0
while time.time() < end:
    hashlib.sha256(buf).hexdigest()
    n += 1
print("cpu_load_a", n, flush=True)
PY
L1=$!
python3 - <<'PY' &
import hashlib, time
buf = bytes((i * 17 + 3) & 0xff for i in range(16 * 1024 * 1024))
end = time.time() + 60
n = 0
while time.time() < end:
    hashlib.sha256(buf).hexdigest()
    n += 1
print("cpu_load_b", n, flush=True)
PY
L2=$!

echo "tap/swipe now (probe 70 s, exits after 50 events)"
python3 /tmp/touch-probe.py 70 50
wait "$L1" "$L2" 2>/dev/null || true

after=$(dmesg 2>/dev/null | grep -c 'apple-z2.*resetting the controller' || true)
echo "reset_after=$after"
echo "battery_after=$(cat /sys/class/power_supply/battery/capacity) temp_after=$(cat /sys/class/thermal/thermal_zone0/temp)"
if [ "$after" -gt "$before" ]; then
  echo "RESULT: NEW TOUCH RESET UNDER LOAD"
  dmesg | grep "apple-z2" | tail -8
else
  echo "RESULT: no new touch reset under load"
fi
