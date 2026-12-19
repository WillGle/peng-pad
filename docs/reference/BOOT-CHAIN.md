# Boot chain (j71 / A7)

Every cold boot is **tethered** to a host and a cable. Nothing is written to the BootROM.

## Chain

```
Cold DFU (05ac:1227)
  -> gaster / checkm8
  -> patched iBSS -> patched iBEC
  -> Apple device tree + trust cache
  -> m1n1
  -> Linux kernel + initramfs
  -> host-backed disk or installed system
```

## Stages

| Stage | Source | Role |
| --- | --- | --- |
| DFU | BootROM | `05ac:1227`; signature checks have not run yet. |
| gaster/checkm8 | Host | Patches BootROM state so unsigned images can load. |
| iBSS | Patched from iPadOS 12.5.8 IPSW | First iBoot stage; loads iBEC. |
| iBEC | Patched from the same IPSW | Loads device tree, trust cache, and m1n1. |
| DeviceTree | `DeviceTree.j71ap.im4p` from the IPSW | Hardware description. |
| Trust cache | Orchard | Allows the unsigned payload to run. |
| m1n1 | Orchard `m1n1.bin` | Sets up hardware, fixes the device tree, starts Linux. |
| Linux | Orchard kernel + initramfs | Runs the installer or the installed system. |

The bootstrap patches come from this iPad's own IPSW. No private keys are extracted; the patches only skip the next-stage signature check that checkm8 already allows.

## Good run (2026-12-06 20:21, run `20261206-152540`)

```
20:19:46  gaster starts; SETUP won after 1120 tries (0 bytes out)
20:19:50  SPRAY
20:19:53  PATCH; device drops
20:20:00  manual countdown second replug ([6s]/[7s])
20:20:13  Now you can boot untrusted images (PWND)
20:20:14  patched iBSS sent
20:20:15  patched iBEC sent
20:20:22  05ac:1014 present; SSH and /dev/nbd0p2 checked
```

`SETUP` byte count is not a pass signal.

## Why DFU is manual

- checkm8 only starts from DFU, not from Linux or iOS.
- iPadOS is gone, and A7 has no Linux command to reset into DFU.
- Power+Home from a cold, off iPad is required every time.

## Installed system boot

From DFU, `orchard launch --ibss` runs the same chain; m1n1 then reads `/boot/loader/entries/*.conf` and boots Linux from internal storage.

## Why it is not "bricked"

The BootROM and DFU always remain. A broken GPT, `/boot`, or root loses Linux, not the device. Recovery is DFU + reinstall or DFU + `idevicerestore` while Apple signs 12.5.8. The real risk is losing data on a full-disk erase.

## Common failures

| Symptom | Cause | Action |
| --- | --- | --- |
| `Pongo did not appear on USB` | Cable or MFi driver issue (checkra1n route) | Use a USB-A cable; cold DFU |
| gaster `exit 127` | libusb path missing | Use `scripts/core/orchard-stable.sh` |
| `orchard devices` empty | iPad asleep or USB NCM gone | Wake it; keep the cable in |
| PATCH reached, no PWND | Exploit missed, often USB `-71`/`-110` stalls | Keep logs, cold DFU, retry after one change |
| `1281` stays | Recovery, not usable by checkm8 | Power off, enter DFU from off |
| `powervr: error -ENODEV` | Mainline does not support A7 GPU | Software rendering only |
