# Rollback: restore iPadOS 12.5.8

This deletes Linux, its boot entries, and all data on the iPad, then installs signed iPadOS 12.5.8 (16H88). It is separate, manual, and needs explicit approval.

## Check signing first

Apple must still sign 12.5.8 for `iPad4,1`. It was signed on 2026-12-05. Check before relying on this path:

```sh
curl -s https://api.ipsw.me/v4/device/iPad4,1?type=ipsw | grep -o '"signed":true' | head -1
```

If this prints nothing, rollback to iPadOS is not possible.

## Requirements

- IPSW: `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw` (2,963,007,018 bytes, SHA-256 `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3`).
- `idevicerestore` (the script uses `nix-shell -p idevicerestore`).
- iPad in Recovery (`05ac:1281`) or DFU (`05ac:1227`). Recovery is more reliable for this script.
- USB data cable, free port, 10–20 minutes.

## Run it

```sh
./scripts/recovery/idevicerestore-reset.sh
```

The script checks the IPSW hash, asks for a typed confirm, starts `usbmuxd`, removes the MFi driver from the path, restores `drivers_autoprobe=1`, and runs `idevicerestore`. Log: `logs/idevicerestore-<timestamp>.log`.

Wait for `Status: Restore Finished` and `DONE`. Do not trust the USB product ID alone; `12ab` remains during setup.

## After restore

1. Let the iPad reach the Hello/setup screen.
2. Confirm with `ideviceinfo` (with `usbmuxd` running): model `iPad4,1`, iOS `12.5.8`, serial `DLXLQ3CAF4YH`.
3. Set `drivers_autoprobe` back to 1 if changed.
4. This deleted Linux. Reinstall from DFU when ready.

## If it fails

- Keep the log. Do not retry blindly.
- For `-110`/`-90` USB errors, power-cycle the iPad, use Recovery mode instead of DFU, and retry.
- Reboot the host if the USB controller has logged many resets.
- Check the IPSW hash again before another try.
