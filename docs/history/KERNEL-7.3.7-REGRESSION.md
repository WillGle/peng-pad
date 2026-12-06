# USB replug timing and the NBD dead end — the 7.3.7 correlation was a false lead

Updated: 2026-12-05 19:10.

## Correction: boot IDs and kernel mapping

The earlier version of this page used boot IDs from before the 18:17 reboot, so
the IDs were off by one. Verified current mapping:

| Boot | Window | Kernel |
|---|---|---|
| `0` | Dec 5 18:17 → now | **7.3.6** |
| `-1` | Dec 5 16:12 → 18:16 | 7.3.7 |
| `-2` | Dec 5 14:13 → 16:11 | 7.3.7 |
| `-3` | Dec 5 12:29 → 13:10 | 7.3.7 |
| `-4` | Dec 5 01:54 → 12:29 | 7.3.7 |
| `-5` | Dec 4 01:30 → Dec 5 00:02 | **7.3.6** |
| `-6` | Dec 3 21:01 → Dec 4 01:30 | **7.3.6** |

The Dec 4 06:58/09:10/10:03/14:24/19:54 successes were in boot `-5` (7.3.6).
The failures after 01:54 Dec 5 were in boots `-4`…`-1` (7.3.7). The 18:17
reboot brought 7.3.6 back as boot `0`. The correlation was real, but it is not
causal.

## Why "7.3.7 causes -110" is wrong

- `-110` is transient and appears on **7.3.6** too. Boot `-5` at Dec 4
  05:52–05:58 shows `USBDEVFS_CONTROL failed ... ret -110` from checkra1n; the
  same boot later reached pwned DFU at 06:58 (SETUP 605 attempts, then
  `PWND:[gaster]`).
- The 18:20/18:22 A/B on 7.3.6 failed with the same `-110`.
- The 18:37 and 18:56 runs on 7.3.6 reached PATCH/PWND when the replug timing
  was right. So the kernel is not the discriminator.

`-110` means a control transfer timed out; it is a transient device/link
condition, not a kernel-version signature.

## Real discriminator: replug inside gaster's window

The successful sequence is:

```text
Stage: PATCH
Unplug and replug the device now (at least 2 times)
→ operator replugs within ~15 s
→ clean re-enumeration with PWND:[gaster]
→ iBSS → iBEC → m1n1
```

Failures die at the replug step. The SETUP attempt count varies widely across
runs: 35, 148, 312, 605, 1650 attempts. High attempts can still succeed (06:58
used 605), so the link is marginal but recoverable; the replug timing and the
physical USB path are the variables.

## New finding: the 1014 disk gadget is unconfigured

After m1n1 the iPad enumerates as `05ac:1014 Orchard Linux`. In the current
`--minimal` runs (`autoprobe=0`):

```text
/sys/bus/usb/devices/1-2/bConfigurationValue = (empty)
/sys/bus/usb/devices/1-2/bNumInterfaces     = (empty)
/sys/bus/usb/devices/1-2/driver             = none
1-2:1.0 … 1-2:1.4 driver                    = none
```

The descriptors contain 5 interfaces (CDC NCM, CDC ACM, vendor-specific
"Orchard Disk"), but the kernel never binds the generic `usb` device driver, so
the gadget is never configured. The guest's NBD client then connects and drops
every 0.5 s:

```text
The system has its disk
The connection dropped: the system waits for its disk. Plug the cable back in
```

No `cdc_ncm` appears. This is **not** a USB replug failure; `lsusb` stays stable
at `05ac:1014`. `--baseline` (`autoprobe=1`) is required for the 1014 stage
because the generic USB driver must configure the gadget. The pwn stage can work
with either autoprobe setting; the disk stage cannot work without configuration.

## Current run: 18:56 v3 image

- PATCH/PWND at 18:57:24, iBSS 18:57:25, iBEC 18:57:29, m1n1 18:57:32,
  `05ac:1014` at 18:57:37.
- No `cdc_ncm` after 8+ minutes; the NBD flap continues.
- `bConfigurationValue` empty; all `1-2:*` interfaces `driver=none`;
  `autoprobe=0`.
- The v3 image is not proven bad: both the low-memory and v3 images reached the
  same unconfigured-1014 stage under `--minimal`.

### 19:14 in-place bind fixed the NBD flap

After the 18:56 run had flapped for ~14 minutes, the in-place commands
succeeded:

```sh
echo 1 | sudo tee /sys/bus/usb/drivers_autoprobe
echo 1-2 | sudo tee /sys/bus/usb/drivers/usb/bind
```

Result:

- `bConfigurationValue=1`.
- `lsusb -t`: If 0/1 `cdc_ncm`, If 2/3 `cdc_acm`, If 4 `usbfs` (Orchard Disk).
- `enp101s0f3u2` is UP/LOWER_UP; `/dev/ttyACM0` exists.
- The Orchard log stops at 19:14:14 with `The system has its disk`; no
  `connection dropped` after the bind.
- The `read_bytes` being static was the guest waiting for the disk, not a boot
  menu. Once the gadget was configured, the guest attached it without input:
  NBD attach at guest monotonic 999.07 s, root mount at 1000.23 s, systemd at
  19:14:20.
- Host NCM `172.16.42.2/30` was added; ping and SSH to `172.16.42.1` work. The
  guest identifies as `peng-pad` (Arch Linux ARM, kernel
  `7.3.0-rc1-orchard-apple-4k`).
- 19:37–19:48: the 2026-12-04 `hwcheck-stress` suite was rerun on `peng-pad`;
  PASS. NBD 28–33 MB/s, SSH ~23 MiB/s, userspace boot 9.757 s, GPU still
  unavailable. See [Benchmarks](BENCHMARKS-20261205.md).
- This confirms the unconfigured 1014 gadget was the NBD flap cause.

## Next actions, in order

1. Cheapest in-place test, without stopping the guest:

```sh
echo 1 | sudo tee /sys/bus/usb/drivers_autoprobe
echo 1-2 | sudo tee /sys/bus/usb/drivers/usb/bind
```

   Then check:

```sh
cat /sys/bus/usb/devices/1-2/bConfigurationValue   # must be 1
lsusb -t
ip -br link
ls -l /dev/ttyACM* 2>/dev/null
```

   If the NBD flap stops and `cdc_ncm` appears, the unconfigured gadget was the
   cause. If `bind` returns `Device or resource busy`, stop Orchard and use
   step 2.

2. Stop the current run and repeat with the **same kernel** (7.3.6), **same
   binary** (`orchard-disklog`), **same image** (v3), but `--baseline` instead
   of `--minimal`:

```sh
export ORCHARD_PATCHED=$HOME/.local/bin/orchard-disklog
./scripts/boot-ipad.sh --baseline disk \
  /mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img
```

   This changes only `autoprobe` 0→1 for the 1014 stage. The replug guidance in
   the script still applies.

3. If the gadget configures (`bConfigurationValue=1`) but there is still no
   `cdc_ncm`/NBD, then the image/guest initramfs is the variable. Compare
   low-memory vs v3 under `--baseline` before blaming the images.

4. Only after that: cable, powered USB 2.0 hub, clean Lightning port, different
   host.

## Links

- [Agent handoff](../AGENT-PROMPT-IPAD-BOOT.md)
- [Experiment notes, 2026-12-05](EXPERIMENT-NOTES-20261205.md)
- [Baseline boot guide](MINIMAL-BOOT-GUIDE.md)
- [Failure log F31](FAILURES.md)
- [18:56 v3 run](../logs/boot-ipad-20261205-185625.log)
- [18:37 low-memory run](../logs/boot-ipad-20261205-183749.log)
- [06:58 success](../logs/install-pty-20261204-065804.log)
