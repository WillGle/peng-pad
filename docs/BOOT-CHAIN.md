# Boot chain on the iPad Air 1 (j71 / A7)

This is the chain that runs on this device. Sources: installer log `logs/install-pty-20261204-065804.log`, Orchard 0.3.x sources, and the DFU and launch tries in `docs/history/`.

## In one line

```
Power+Home -> DFU (05ac:1227)
  -> gaster/checkm8 (code runs in the BootROM)
  -> patched iBSS -> patched iBEC
  -> Apple device tree + trust cache
  -> m1n1
  -> Linux kernel + initramfs (RAM payload)
  -> installer writes GPT/boot/root, or boots the installed system
```

Every cold boot repeats it. This is **tethered**. Nothing is written to the BootROM. Power loss means you need DFU from a host again.

## Run that worked (2026-12-06 20:21)

From `logs/pipeline/20261206-152540/orchard-20261206-201939.log`:

```
20:19:46  gaster starts; SETUP won after 1120 tries (0 bytes out)
20:19:50  SPRAY, ret true
20:19:53  PATCH; device drops
20:20:00  manual replug cycle 2 ([6s]/[7s] of the countdown)
20:20:13  Now you can boot untrusted images (PWND)
20:20:14  patched iBSS sent
20:20:15  patched iBEC sent
20:20:22  05ac:1014 present; SSH and /dev/nbd0p2 checked
```

`SETUP` showed 0 bytes and the exploit still worked. The byte count is not a pass signal. The second physical replug in the countdown was the step that mattered.

## Why the bypass works

- checkm8 is a BootROM bug in DFU mode on A5–A11. Apple cannot fix it on sold devices.
- gaster is the checkm8 tool Orchard uses. On this iPad it prints `CPID: 0x8960` (A7) and `Now you can boot untrusted images.` when it works.
- The bypass ends with a power cycle. There is no permanent jailbreak.

## Why DFU is manual

- checkm8 can only start from DFU, not from Linux or iOS.
- iPadOS is wiped, so no in-iOS tool can enter DFU.
- A7 has no software command that resets into DFU from Linux.
- So every cold boot needs the Power+Home steps (or a jig).

## Stages

| Stage | Source | Role |
| --- | --- | --- |
| DFU | BootROM | Shows `05ac:1227`. Signature checks have not run yet. |
| gaster/checkm8 | Host | Patches BootROM state so unsigned images load. |
| iBSS | Apple IPSW 12.5.8 16H88, patched | First iBoot stage. Loads iBEC. |
| iBEC | Apple IPSW, patched | Second stage. Takes device tree, trust cache, m1n1. |
| DeviceTree | `DeviceTree.j71ap.im4p` from the IPSW | Hardware facts for the boot stages. |
| trust cache | Orchard | Lets the unsigned payload run. |
| m1n1 | Orchard `m1n1.bin` | Bootloader. Sets up hardware, fixes the device tree, loads Linux. |
| Linux | Orchard kernel `apple-4k` + initramfs | Runs the installer or the installed system. |

Hashes in the device data (`devices/j71/boot.json`):

```
iBSS:       2a417a04356b6345d8201d89fb643bcb3135fd2a59f4ff166ec4f05b7cc4de39
iBEC:       90d81ca5a9851f3e7574e2d31a7dc9bc84c1e20d634e19bf6a2b4313b6c3df0
DeviceTree: a32f01f6e440f7121ea749b9b0b1482dc92cc9dfc664717aab256b2b5143d
IPSW:       8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
```

The patched iBSS/iBEC/DeviceTree come from this iPad's own IPSW. No private keys are pulled out. The patches only skip the signature check for the next stage, which checkm8 already allows.

## m1n1 payload

The host joins `m1n1 + kernel + initramfs + DTB`. m1n1 boots it with `console=tty0 loglevel=7 rdinit=/init`. For an installed system, m1n1 reads `/boot/loader/entries/*.conf` and boots that entry.

## Boot an installed system

```
off -> Power+Home -> DFU
-> orchard launch --ibss
-> gaster/checkm8 -> patched iBSS/iBEC -> m1n1
-> kernel + initramfs from /boot -> Linux
```

- `orchard launch --list` lists entries. `--entry ID` picks one.
- `orchard-warm-restart` uses kexec to return to the installed system from a RAM payload without DFU. It does not survive power loss.

## Why "bricked" is the wrong word

- The BootROM and DFU stay.
- A broken GPT, `/boot`, or root loses Linux or iOS, not the device.
- Recovery is DFU + reinstall, or DFU + `idevicerestore` while Apple signs 12.5.8.
- The real risk is losing data on a full-disk erase.

## Failure modes seen on this device

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Pongo did not appear on USB` | Apple USB-C to Lightning cable, or MFi driver timeout | Use USB-A to Lightning or another cable. Block `apple_mfi_fastcharge`. Reset the port. |
| gaster `exit 127` | `LD_LIBRARY_PATH` misses libusb | Export the libusb path (the wrapper does this). |
| `orchard devices` empty | iPad asleep, USB NCM gone | Tap the screen or Home. Keep the cable in. |
| sudo password mismatch | `secrets/password.txt` differs from the hash on the device | RAM payload + `chpasswd`. |
| `powervr: error -ENODEV` | Mainline PowerVR does not support the A7 G6430 | Software rendering only. |
| touch errors `-75`/`-71` | Controller frame errors under memory pressure | Lower memory load. The driver resets itself. |
| PATCH reached, no `PWND` | Exploit did not take. Device stops answering descriptor reads. | Keep logs. Power off. Cold DFU. Change one thing. |
