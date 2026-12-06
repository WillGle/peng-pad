# Device facts

## Model

- iPad Air (1st generation), Wi-Fi only: `iPad4,1`, board `j71`.
- SoC: Apple A7 (`CPID:0x8960`), 64-bit, boot ROM vulnerable to checkm8.
- ECID: `000005B42BBEFF90` (this device; appears in every DFU serial).
- RAM: 1 GB. Display: 1536×2048, simple framebuffer under Linux.
- Storage: 32 GB class, exposed as `/dev/asp0n1` on the device.
- No camera driver, no USB host, no hardware video decode, no usable GPU
  acceleration in mainline.

## USB identity

| ID | Meaning |
| --- | --- |
| `05ac:1227` | DFU — the only state checkm8 can start from |
| `05ac:1281` | Recovery — normal transient between iBSS/iBEC and m1n1 |
| `05ac:12ab` | Restore environment / iOS setup |
| `05ac:1014` | Orchard Linux gadget (disk or installed system) |

The DFU serial carries the identifiers:

```
CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:10 ECID:000005B42BBEFF90 IBFL:1C
SRTG:[iBoot-1704.10]
```

After a successful pwn, the serial gains ` PWND:[gaster]`. That is the
milestone: a DFU device without it has not been exploited.

A `12ab` device can be in restore mode or in normal iOS setup — check with
`ideviceinfo` and usbmuxd, not the product ID alone. A `1281` that does not
move on within a few minutes means the iPad is stuck in recovery: power off
and enter DFU from off.

## USB network

- Host interface: `172.16.42.2/30`, MTU 1500, `cdc_ncm`.
- Device: `172.16.42.1/30`.
- SSH user `tablet` (password in `secrets/password.txt`); root is reached by
  `sudo` on the device.
- The host must not route default traffic to this link. If NetworkManager
  picks it up, mark the profile `ipv4.never-default yes`.

## Storage layout after a full-disk install

- `asp0n1p1`: 1 GiB FAT32 `/boot` (kernel, initramfs, device tree,
  `loader/entries`).
- `asp0n1p2`: ext4 root (30.9 GB in the current Arch image).
- GPT is written by the installer; the BootROM area is untouched.

## Kernel

- Orchard kernel: `7.3.0-rc1-orchard-apple-4k` (the image tested at 15:28).
- Host kernel during the tests: `7.3.7`. Kernel version was ruled out as the
  pwn discriminator (see `docs/history/KERNEL-7.3.7-REGRESSION.md`).

## Power

- Charges from a wall charger; a laptop USB port gives a ~500 mA fallback and
  may not keep up under load.
- Battery temperature under stress stayed around 34–38 °C in earlier tests.

## Rollback

iPadOS 12.5.8 (16H88) is still signed (as of 2026-12-05) and the IPSW is in
`firmware/`. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).
