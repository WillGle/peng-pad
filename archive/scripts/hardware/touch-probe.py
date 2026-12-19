#!/usr/bin/env python3
"""Read raw touch events from /dev/input/event2 for 60 s and summarize."""
import select
import struct
import sys
import time

PATH = "/dev/input/event2"
FMT = "qqHHi"  # struct timeval (2x long), type, code, value on LP64
SIZE = struct.calcsize(FMT)
DURATION = int(sys.argv[1]) if len(sys.argv) > 1 else 180
MAX_EVENTS = int(sys.argv[2]) if len(sys.argv) > 2 else 30
END = time.time() + DURATION


def touch_irq():
    try:
        with open("/proc/interrupts", encoding="ascii", errors="replace") as f:
            for line in f:
                if "apple-z2-irq" in line:
                    return line.strip()
    except OSError:
        pass
    return "unavailable"


print("irq_start", touch_irq(), flush=True)
counts = {}
events = 0
try:
    with open(PATH, "rb", buffering=0) as f:
        while time.time() < END and events < MAX_EVENTS:
            ready, _, _ = select.select([f], [], [], 0.5)
            if not ready:
                continue
            data = f.read(SIZE)
            if len(data) < SIZE:
                break
            sec, usec, typ, code, val = struct.unpack(FMT, data)
            events += 1
            counts[(typ, code)] = counts.get((typ, code), 0) + 1
            if events <= 25:
                print(f"{sec}.{usec:06d} type={typ} code={code} value={val}", flush=True)
except Exception as exc:
    print("touch probe error:", exc, flush=True)

print("irq_end", touch_irq(), flush=True)
print("events", events, flush=True)
print("top", sorted(counts.items(), key=lambda kv: -kv[1])[:12], flush=True)
