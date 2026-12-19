# Device facts

## Model

- iPad Air 1, Wi-Fi only: `iPad4,1`, board `j71`.
- SoC: Apple A7 (`CPID:0x8960`), 64-bit. The BootROM has the checkm8 bug.
- ECID: `000005B42BBEFF90`. It shows in every DFU serial.
- RAM: 1 GB. Display: 1536×2048, plain framebuffer under Linux.
- Storage: 32 GB class, `/dev/asp0n1` on the device.
- Mainline limits: no camera driver, no USB host, no hardware video decode, no usable GPU speed-up.

## USB IDs

| ID | Meaning |
| --- | --- |
| `05ac:1227` | DFU. The only state where checkm8 can start. |
| `05ac:1281` | Recovery. Normal briefly between iBSS/iBEC and m1n1. |
| `05ac:12ab` | Restore or iOS setup. Should not appear on peng-pad. |
| `05ac:1014` | Orchard Linux gadget. |

DFU serial example:

```
CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:10 ECID:000005B42BBEFF90 IBFL:1C
SRTG:[iBoot-1704.10]
```

After a successful exploit, the serial gains ` PWND:[gaster]`. A DFU device without it is not exploited.

If `1281` stays for minutes, the iPad is stuck in Recovery. Power off and enter DFU from off. If `12ab` appears, check with `ideviceinfo` and usbmuxd.

## USB network

- Host: `172.16.42.2/30`, MTU 1500, driver `cdc_ncm`.
- Device: `172.16.42.1/30`.
- SSH user: `tablet` (password in `secrets/password.txt`). Use `sudo` on the device for root.
- Do not route normal host traffic through this link. Set NetworkManager to `ipv4.never-default yes` if needed.

## Storage layout after full-disk install

- `asp0n1p1`: 1 GiB FAT32 `/boot` (kernel, initramfs, device tree, `loader/entries`).
- `asp0n1p2`: ext4 root (about 30.9 GB in the Arch image).
- The installer writes GPT. BootROM and Apple firmware areas are untouched.

## Kernel and host

- Orchard kernel: `7.3.0-rc1-orchard-apple-4k`.
- Host: NixOS on kernel 7.3.9. A7 boot reliability is being tested with the Orchard #934 old USB enumeration fix; see the handoff.

## Power

- Use a wall charger. A laptop USB port may not keep up under load.
- Battery temperature stayed around 34–38 °C in past stress tests.

## Rollback

iPadOS 12.5.8 (16H88) was still signed on 2026-12-05. The IPSW is in `firmware/`. Check current signing before relying on it. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).
