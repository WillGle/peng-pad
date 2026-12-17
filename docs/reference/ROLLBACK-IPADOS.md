# Rollback: restore iPadOS 12.5.8

This deletes everything on the iPad: Linux, its boot entries, and all data. Then it installs signed iPadOS 12.5.8 (16H88). This is separate, never automatic, and needs explicit approval.

## Is it still possible?

Apple must still sign 12.5.8 for `iPad4,1`. It was signed on 2026-12-05. Check before you rely on this path:

```sh
curl -s https://api.ipsw.me/v4/device/iPad4,1?type=ipsw | grep -o '"signed":true' | head -1
```

If that prints nothing, the restore will fail. This device cannot go back to iPadOS then.

## What you need

- IPSW: `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw`, 2,963,007,018 bytes, SHA-256 `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3`.
- `idevicerestore` (the script uses `nix-shell -p idevicerestore`).
- The iPad in Recovery (`05ac:1281`, `IBFL:1D`) or DFU (`05ac:1227`, `IBFL:1C`). Recovery is better: it shows up reliably, while the pwned-DFU step is the one that has been failing.
- A USB data cable, a free USB port, 10–20 minutes.

## Run it

```sh
./scripts/recovery/idevicerestore-reset.sh
```

The script:

1. Checks the IPSW size and SHA-256.
2. Asks for a typed confirm.
3. Turns on `usbmuxd`, removes the MFi driver from the path, sets `drivers_autoprobe` back to 1.
4. Runs `idevicerestore -e -y` (with `-R` in Recovery mode) and logs to `logs/idevicerestore-<timestamp>.log`.

Wait for `Status: Restore Finished` and `DONE` in the log. Do not judge by the USB product ID alone: `12ab` stays after the restore while the setup assistant runs.

## After the restore

1. Let the iPad finish booting to the Hello and setup screen.
2. Confirm with `ideviceinfo` (needs `usbmuxd` on): model `iPad4,1`, iOS `12.5.8`, serial `DLXLQ3CAF4YH`.
3. Set `drivers_autoprobe` back to 1 if a script changed it.
4. If the goal was Linux, this deleted it. Reinstall from DFU when ready.

## If the restore fails

- Keep the log. Do not retry blind.
- `-110`/`-90` USB errors during device listing: power-cycle the iPad, try Recovery mode (not DFU), and rerun.
- Reboot the host if the USB controller has logged many resets.
- Check the IPSW hash again before another try.
