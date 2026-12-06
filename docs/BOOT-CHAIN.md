# Boot chain on the iPad Air 1 (j71 / A7)

This is the chain that actually runs on this device, based on the installer
log `logs/install-pty-20261204-065804.log`, Orchard 0.3.x sources, and the
DFU/launch attempts in `docs/history/`.

## In one line

```
Power+Home → DFU (05ac:1227)
  → gaster/checkm8 (code execution in the BootROM)
  → patched iBSS → patched iBEC
  → Apple device tree + trust cache
  → m1n1
  → Linux kernel + initramfs (RAM payload)
  → installer writes GPT/boot/root, or launches the installed system
```

Every cold boot repeats it. This is **tethered**: nothing is written to the
BootROM, so power loss always means DFU from a host again.

## Verified run (2026-12-06 20:21)

Timeline from `logs/pipeline/20261206-152540/orchard-20261206-201939.log`:

```
20:19:46  gaster starts; SETUP won after 1120 attempts (0 bytes out)
20:19:50  SPRAY, ret true
20:19:53  PATCH; device drops
20:20:00  manual replug cycle 2 ([6s]/[7s] of the countdown)
20:20:13  Now you can boot untrusted images (PWND)
20:20:14  sending patched iBSS
20:20:15  sending patched iBEC
20:20:22  05ac:1014 present; SSH and /dev/nbd0p2 verified
```

`SETUP` reported 0 bytes and the exploit still worked, so the byte count is
not a success signal. The second physical replug in the countdown was the
decisive step.

## Why the bypass works

- checkm8 is a BootROM use-after-free in DFU mode on A5–A11. Apple cannot
  patch it on sold devices.
- gaster is the checkm8 implementation Orchard uses. On this iPad it prints
  `CPID: 0x8960` (A7) and `Now you can boot untrusted images.` on success.
- The bypass ends with a power cycle; there is no permanent jailbreak.

## Why DFU is manual

- checkm8 can only start from DFU, not from Linux or iOS.
- iPadOS is wiped, so there is no in-iOS tool to enter DFU.
- A7 has no software command that resets into DFU from Linux.
- So every cold boot needs the Power+Home sequence (or a mechanical jig).

## Stages

| Stage | Source | Role |
| --- | --- | --- |
| DFU | BootROM | Exposes `05ac:1227`; signature checks have not run yet |
| gaster/checkm8 | Host | Patches BootROM state so unsigned images are accepted |
| iBSS | Apple IPSW 12.5.8 16H88, patched | First iBoot stage; loads iBEC |
| iBEC | Apple IPSW, patched | Second stage; accepts device tree, trust cache, m1n1 |
| DeviceTree | `DeviceTree.j71ap.im4p` from the IPSW | Hardware description for the boot stages |
| trust cache | Orchard | Allows the unsigned payload |
| m1n1 | Orchard `m1n1.bin` | Bootloader: init hardware, fix DT, load Linux |
| Linux | Orchard kernel `apple-4k` + initramfs | Runs the installer or the installed system |

Reference hashes in the device data (`devices/j71/boot.json`):

```
iBSS:       2a417a04356b6345d8201d89fb643bcb3135fd2a59f4ff166ec4f05b7cc4de39
iBEC:       90d81ca5a9851f3e7574e2d57a31dc9bc84c1e20d634e19bf6a2b4313b6c3df0
DeviceTree: a32f01f6e440f7121ea749c9b0b1482dc92cc9dfc664717aab125656b2b5143d
IPSW:       8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
```

The patched iBSS/iBEC/DeviceTree come from the iPad's own IPSW. No private
keys are extracted. The patches only remove signature checks for the next
stage, which checkm8 already permits.

## m1n1 payload

The host assembles `m1n1 + kernel + initramfs + DTB` and m1n1 boots it with
`console=tty0 loglevel=7 rdinit=/init`. For an installed system, m1n1 reads
`/boot/loader/entries/*.conf` instead and boots that entry.

## Booting an installed system

```
off → Power+Home → DFU
→ orchard launch --ibss
→ gaster/checkm8 → patched iBSS/iBEC → m1n1
→ kernel + initramfs from /boot → Linux
```

- `orchard launch --list` lists entries; `--entry ID` picks one.
- `orchard-warm-restart` uses kexec to return to the installed system from a
  RAM payload without another DFU. It does not survive power loss.

## Why "bricked" is the wrong word

- The BootROM and DFU always remain.
- A broken GPT, `/boot`, or root filesystem loses Linux/iOS, not the device.
- Recovery is DFU + reinstall, or DFU + `idevicerestore` while Apple signs
  12.5.8.
- The real risk is losing data on a full-disk erase.

## Failure modes seen on this device

| Symptom | Cause | Handling |
| --- | --- | --- |
| `Pongo did not appear on USB` | Apple USB-C→Lightning cable, or MFi driver timeout | Use a USB-A→Lightning or another cable; block `apple_mfi_fastcharge`; reset the port |
| gaster `exit 127` | Missing libusb in `LD_LIBRARY_PATH` | Export the libusb path (the wrapper does this) |
| `orchard devices` empty | iPad asleep, USB NCM gone | Tap the screen/Home, keep the cable |
| sudo password mismatch | `secrets/password.txt` differs from the installed hash | RAM payload + `chpasswd` |
| `powervr: error -ENODEV` | Mainline PowerVR does not support the A7 G6430 | Software rendering only |
| touch errors `-75`/`-71` | Controller frame errors under memory pressure | Reduce memory pressure; the driver resets itself |
| PATCH reached, no `PWND` | Exploit did not take; device stops answering descriptors | Keep logs, power off, cold DFU, change one variable |
