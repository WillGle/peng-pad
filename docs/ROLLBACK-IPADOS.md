# Rollback: restore iPadOS 12.5.8

This erases everything on the iPad: Linux, its boot entries, and all data,
then installs signed iPadOS 12.5.8 (16H88). It is a separate operation, never
automatic, and needs explicit approval.

## Is it still possible?

Apple must still be signing 12.5.8 for `iPad4,1`. It was signed on
2026-12-05. Check before relying on this path:

```sh
curl -s https://api.ipsw.me/v4/device/iPad4,1?type=ipsw | grep -o '"signed":true' | head -1
```

If that prints nothing, the restore will fail and this device cannot go back
to iPadOS.

## What you need

- IPSW: `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw`, 2,963,007,018 bytes,
  SHA-256 `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3`.
- `idevicerestore` (the script uses `nix-shell -p idevicerestore`).
- The iPad in Recovery (`05ac:1281`, `IBFL:1D`) or DFU (`05ac:1227`,
  `IBFL:1C`). Recovery is preferred: it enumerates reliably, while the
  pwned-DFU re-enumeration is the step that has been failing.
- A USB data cable; a free USB port; enough time (10–20 min).

## Run it

```sh
./scripts/idevicerestore-reset.sh
```

The script:

1. Verifies the IPSW size and SHA-256.
2. Requires a typed confirmation.
3. Enables `usbmuxd`, removes the MFi driver from the path, resets
   `drivers_autoprobe` to 1.
4. Runs `idevicerestore -e -y` (with `-R` in Recovery mode) and logs to
   `logs/idevicerestore-<timestamp>.log`.

Wait for `Status: Restore Finished` and `DONE` in the log. Do not judge by
the USB product ID alone: `12ab` stays after the restore while the setup
assistant runs.

## After the restore

1. Let the iPad finish booting to the Hello/setup screen.
2. Confirm with `ideviceinfo` (needs `usbmuxd` active): model `iPad4,1`,
   iOS `12.5.8`, serial `DLXLQ3CAF4YH`.
3. Set `drivers_autoprobe` back to 1 if a script changed it.
4. If the goal was Linux, this erased it; reinstall from DFU when ready.

## If the restore fails

- Keep the log; do not retry blindly.
- `-110`/`-90` USB errors during enumeration: power-cycle the iPad, try
  Recovery mode (not DFU), and rerun.
- Reboot the host if the xHCI controller has logged repeated resets.
- Verify the IPSW hash again before trying another restore.
