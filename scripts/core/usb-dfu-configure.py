#!/usr/bin/env python3
"""Keep Apple DFU devices configured while an exploit runs.

On this host the iPad's BootROM DFU device (05ac:1227) often enumerates
without a configuration: bConfigurationValue is empty and no driver is bound.
usbcore normally selects configuration 1 at probe, but when that request is
missed the device stays unconfigured. Tools that insist on a configured
device then never see it:

  * checkra1n prints "Waiting for DFU mode devices" and waits for its whole
    120 s attempt, and
  * after checkm8 the download-mode device (serial YOLO:checkra1n) comes back
    the same way, so the Pongo upload is refused and Orchard reports
    "Pongo did not appear on USB".

Selecting configuration 1 through usbfs is what usbcore would have done. It
needs no root: the Orchard udev rule already gives the logged-in user the
device node. The helper watches sysfs and does it as soon as such a device
appears, so the exploit never races the configuration.

Run it in the background for as long as the installer runs:

    scripts/core/usb-dfu-configure.py --log logs/usb-dfu-configure.log

Stop it with SIGTERM or SIGINT. Exit status is 0 on a clean stop.
"""
from __future__ import annotations

import argparse
import fcntl
import glob
import os
import signal
import struct
import sys
import time

APPLE_VID = "05ac"
DFU_PID = "1227"
USBDEVFS_SETCONFIGURATION = 0x80045505  # _IOR('U', 5, unsigned int)
STOP = False


def log(path: str | None, message: str) -> None:
    line = f"{time.strftime('%Y-%m-%d %H:%M:%S')} {message}"
    print(line, flush=True)
    if path:
        with open(path, "a", encoding="utf-8") as f:
            print(line, file=f, flush=True)


def read(path: str) -> str:
    with open(path, encoding="ascii", errors="replace") as f:
        return f.read().strip()


def unconfigured_dfu() -> list[tuple[str, str]]:
    """Yield (sysfs dir, usbfs node) for every unconfigured Apple DFU device."""
    found: list[tuple[str, str]] = []
    for dev in glob.glob("/sys/bus/usb/devices/*"):
        try:
            if read(f"{dev}/idVendor") != APPLE_VID:
                continue
            if read(f"{dev}/idProduct") != DFU_PID:
                continue
            if read(f"{dev}/bConfigurationValue"):
                continue
            bus = int(read(f"{dev}/busnum"))
            num = int(read(f"{dev}/devnum"))
        except (OSError, ValueError):
            continue
        found.append((dev, f"/dev/bus/usb/{bus:03d}/{num:03d}"))
    return found


def configure(node: str) -> str | None:
    """Select configuration 1; return an error string on failure."""
    try:
        fd = os.open(node, os.O_RDWR)
    except OSError as e:
        return f"open {node}: {e.strerror}"
    try:
        fcntl.ioctl(fd, USBDEVFS_SETCONFIGURATION, struct.pack("I", 1))
        return None
    except OSError as e:
        return f"SET_CONFIGURATION {node}: {e.strerror} (errno {e.errno})"
    finally:
        os.close(fd)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--log", help="also append messages to this file")
    parser.add_argument("--interval", type=float, default=0.2,
                        help="seconds between sysfs scans (default 0.2)")
    parser.add_argument("--once", action="store_true",
                        help="scan once, configure, then exit")
    args = parser.parse_args()

    def stop(signum, _frame):
        global STOP
        STOP = True

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    failed: dict[str, str] = {}
    while not STOP:
        seen: set[str] = set()
        for dev, node in unconfigured_dfu():
            seen.add(node)
            err = configure(node)
            if err is None:
                log(args.log, f"configured {dev} ({node})")
                failed.pop(node, None)
            elif failed.get(node) != err:
                # Report a stuck device once, not every scan.
                failed[node] = err
                log(args.log, f"cannot configure {dev}: {err}")
        for node in list(failed):
            if node not in seen:
                failed.pop(node, None)
        if args.once:
            break
        time.sleep(max(args.interval, 0.05))
    return 0


if __name__ == "__main__":
    sys.exit(main())
