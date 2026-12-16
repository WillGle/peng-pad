# Device facts

## Model

- iPad Air 1, Wi-Fi only: `iPad4,1`, board `j71`.
- SoC: Apple A7 (`CPID:0x8960`), 64-bit. Boot ROM has the checkm8 bug.
- ECID: `000005B42BBEFF90` (this device; it shows in every DFU serial).
- RAM: 1 GB. Display: 1536×2048, plain framebuffer under Linux.
- Storage: 32 GB class. On the device it is `/dev/asp0n1`.
- No camera driver, no USB host, no hardware video decode, no usable GPU speed-up in mainline.

## USB identity

| ID | Meaning |
| --- | --- |
| `05ac:1227` | DFU. The only state checkm8 can start from. |
| `05ac:1281` | Recovery. Normal for a short time between iBSS/iBEC and m1n1. |
| `05ac:12ab` | Restore or iOS setup. |
| `05ac:1014` | Orchard Linux gadget (disk or installed system). |

The DFU serial holds the facts:

```
CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:10 ECID:000005B42BBEFF90 IBFL:1C
SRTG:[iBoot-1704.10]
```

After a good pwn, the serial gains ` PWND:[gaster]`. That is the milestone. A DFU device without it is not exploited.

A `12ab` device can be in restore mode or in normal iOS setup. Check with `ideviceinfo` and usbmuxd, not the product ID alone. A `1281` that stays for minutes means the iPad is stuck in recovery. Power off and enter DFU from off.

## USB network

- Host side: `172.16.42.2/30`, MTU 1500, `cdc_ncm`.
- Device: `172.16.42.1/30`.
- SSH user is `tablet` (password in `secrets/password.txt`). Root comes from `sudo` on the device.
- The host must not route normal traffic through this link. If NetworkManager takes it, set the profile to `ipv4.never-default yes`.

## Storage layout after a full-disk install

- `asp0n1p1`: 1 GiB FAT32 `/boot` (kernel, initramfs, device tree, `loader/entries`).
- `asp0n1p2`: ext4 root (30.9 GB in the current Arch image).
- The installer writes GPT. The BootROM area stays untouched.

## Kernel

- Orchard kernel: `7.3.0-rc1-orchard-apple-4k` (the image tested at 15:28).
- Host kernel in tests: `7.3.7`. The kernel version was ruled out as the pwn cause (see `docs/history/KERNEL-7.3.7-REGRESSION.md`).

## Power

- Charges from a wall charger. A laptop USB port gives about 500 mA fallback and may not keep up under load.
- Battery temperature stayed around 34–38 °C in past stress tests.

## Rollback

iPadOS 12.5.8 (16H88) was still signed on 2026-12-05. The IPSW is in `firmware/`. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).
