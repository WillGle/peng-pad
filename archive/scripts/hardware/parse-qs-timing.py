#!/usr/bin/env python3
"""Summarize Qt Quick frame timing from a QSG_RENDER_TIMING log.

Qt logs, per window and thread, lines such as:

  [window 0x...][gui thread] polishAndSync: start, elapsed since last call: 16 ms
  [window 0x...][render thread 0x...] syncAndRender: start, elapsed since last call: 16 ms
  [window 0x...][render thread 0x...] syncAndRender: frame rendered in 4ms, sync=1, render=3, swap=0
  [window 0x...][render thread 0x...] time in renderer: total=5ms, preprocess=0, updates=1, rendering=4

Usage:
  scripts/hardware/parse-qs-timing.py LOG [--json] [--top N]

The summary is frame pacing (intervals between render-loop calls) and the
time Qt spends rendering one frame. It is not input-to-photon latency: pair it
with a touch probe and a high-speed camera or an input timestamp you control.
"""
import argparse
import json
import re
import statistics
import sys

ANSI = re.compile(r"\x1b\[[0-9;]*m")
WINDOW = re.compile(r"\[window (0x[0-9a-f]+|\(null\))\]")
THREAD = re.compile(r"\[(gui thread|render thread(?: 0x[0-9a-f]+)?)\]")
LOOP = re.compile(r"(polishAndSync|syncAndRender): start, elapsed since last call: (\d+) ms")
FRAME = re.compile(r"syncAndRender: frame rendered in (\d+)ms, sync=(\d+), render=(\d+), swap=(\d+)")
RENDERER = re.compile(r"time in renderer: total=(\d+)ms, preprocess=(\d+), updates=(\d+), rendering=(\d+)")


def percentile(values, p):
    if not values:
        return None
    ordered = sorted(values)
    if len(ordered) == 1:
        return ordered[0]
    rank = (len(ordered) - 1) * p / 100.0
    low = int(rank)
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (ordered[high] - ordered[low]) * (rank - low)


def stats(values):
    if not values:
        return {"count": 0}
    return {
        "count": len(values),
        "min_ms": min(values),
        "p50_ms": round(percentile(values, 50), 1),
        "p90_ms": round(percentile(values, 90), 1),
        "p99_ms": round(percentile(values, 99), 1),
        "max_ms": max(values),
        "mean_ms": round(statistics.fmean(values), 1),
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("log", help="QSG_RENDER_TIMING log (or - for stdin)")
    ap.add_argument("--json", action="store_true", help="emit JSON instead of text")
    ap.add_argument("--top", type=int, default=5, help="windows to show in text output")
    args = ap.parse_args()

    stream = sys.stdin if args.log == "-" else open(args.log, encoding="utf-8", errors="replace")
    data = {}
    last_window = "unknown"
    with stream:
        for raw in stream:
            line = ANSI.sub("", raw)
            window_match = WINDOW.search(line)
            if window_match:
                last_window = window_match.group(1)
            window = last_window
            entry = data.setdefault(window, {
                "gui_intervals": [],
                "render_intervals": [],
                "frame_total": [],
                "sync": [],
                "render": [],
                "swap": [],
                "renderer_total": [],
            })

            loop = LOOP.search(line)
            if loop:
                name, elapsed = loop.group(1), int(loop.group(2))
                key = "gui_intervals" if name == "polishAndSync" else "render_intervals"
                entry[key].append(elapsed)
                continue

            frame = FRAME.search(line)
            if frame:
                total, sync, render, swap = (int(x) for x in frame.groups())
                entry["frame_total"].append(total)
                entry["sync"].append(sync)
                entry["render"].append(render)
                entry["swap"].append(swap)
                continue

            renderer = RENDERER.search(line)
            if renderer:
                total, _preprocess, _updates, _rendering = (int(x) for x in renderer.groups())
                entry["renderer_total"].append(total)

    result = {
        "windows": {
            window: {
                "gui_interval": stats(entry["gui_intervals"]),
                "render_interval": stats(entry["render_intervals"]),
                "frame_total": stats(entry["frame_total"]),
                "sync": stats(entry["sync"]),
                "render": stats(entry["render"]),
                "swap": stats(entry["swap"]),
                "renderer_total": stats(entry["renderer_total"]),
            }
            for window, entry in data.items()
        }
    }

    if args.json:
        json.dump(result, sys.stdout, indent=2, sort_keys=True)
        print()
        return

    if not data:
        print("no Qt Quick timing lines found; is QSG_RENDER_TIMING=1 set?", file=sys.stderr)
        raise SystemExit(1)

    ordered = sorted(data.items(), key=lambda item: len(item[1]["frame_total"]), reverse=True)
    for window, entry in ordered[: args.top]:
        print(f"window {window}")
        for label, key in (("gui interval", "gui_intervals"),
                           ("render interval", "render_intervals"),
                           ("frame total", "frame_total"),
                           ("renderer total", "renderer_total")):
            summary = stats(entry[key])
            if summary["count"]:
                print(f"  {label:15s} n={summary['count']:4d} "
                      f"p50={summary['p50_ms']:>6} p90={summary['p90_ms']:>6} "
                      f"p99={summary['p99_ms']:>6} max={summary['max_ms']:>6} ms")
        for label, key in (("sync", "sync"), ("render", "render"), ("swap", "swap")):
            summary = stats(entry[key])
            if summary["count"]:
                print(f"  {label:15s} p50={summary['p50_ms']:>4} p90={summary['p90_ms']:>4} "
                      f"max={summary['max_ms']:>4} ms")


if __name__ == "__main__":
    main()
