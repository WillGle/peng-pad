# Test plan

Test in three layers, cheapest first: offline host tests, guest/image tests, then real hardware. Offline tests must never touch the iPad.

## Rules

- One change per try. Write it down before running.
- Keep every log from a failed try.
- Separate these results: device appears, system boots, system is usable.
- A test that needs the iPad only counts when run on the iPad.

## 1. Offline host tests

```sh
./tests/run-all.sh --quick     # syntax, offline pipeline suite, install preflight
./tests/run-all.sh             # also hashes the 2.8 GB IPSW
./tests/check_static.sh        # manifest, script index, docs links, git hygiene
./debug/image.sh --hash        # image size and SHA-256
./debug/state.sh               # checkpoint, gates, lock
```

Expected: pipeline suite passes, static checks pass, image hash matches `SHA256SUMS-v3`, lock is free when idle.

## 2. Guest and image tests

- **QEMU:** boot the Arch image as a disk; confirm multi-user, SSH over a fake link, desktop start, and no failed units.
- **RAM payload:** `./scripts/core/orchard-stable.sh run hardware-check --device j71 --ibss --wait 300 --busy-cpu` runs a payload in RAM without writing NAND.
- **Warm restart:** `orchard-warm-restart` from RAM returns to the installed system without DFU.

## 3. Hardware boot chain

Needs: cold DFU from an off iPad, exactly one `05ac:1227`, writable node, no `1281`/`1014`, charged battery, free lock.

```sh
./pipeline/run.sh --new-run --mode disk
```

Pass order:

1. Old USB enumeration quirk is ON for the DFU port; gaster reaches `PATCH` and then `PWND:[gaster]`.
2. `Now you can boot untrusted images` appears; iBSS/iBEC/m1n1 upload starts.
3. `05ac:1014` appears and is set up.
4. SSH answers. Root is `/dev/nbd0p2` (disk mode) or `/dev/asp0n1p2` (installed). `systemctl --failed` is clean.
5. `BOOT_OK=1`.

Good run so far: 2026-12-06 20:21, run `20261206-152540`. The old-scheme USB fix (`Orchard #934`) and watchdog are in place but not yet hardware-tested. Repeat at least three cold boots before calling the chain reliable.

## 4. Post-boot hardware checks

| Area | Check | Pass |
| --- | --- | --- |
| Display | `grim`, 1536×2048 | Screenshot saved |
| Touch | tap, drag, on-screen keyboard | Input reaches apps |
| Wi-Fi | connect to known AP | Association + DHCP |
| Bluetooth | scan and pair keyboard | Pair and type |
| Audio | play tone, record 5 s | Signal above zero |
| Power | battery and temperature | Stable under load |
| USB | NCM ping + SSH, serial console | Both work |
| Storage | write/read 128 MiB + fsync | Hashes match, no stall |

Record image path, kernel version, session, renderer, power source, and brightness for each result.

## 5. Speed and stability baseline

- `free -m`, `zramctl`, `swapon`, `/proc/pressure/*`, `vmstat 1`.
- Cold and warm boot time, DFU hit rate.
- SSH latency, throughput, remote-GUI latency.
- Battery percent per hour at idle and under remote work.
- Idle target: RAM < 300 MB, swap < 200 MB, CPU idle > 95%, no `kswapd0` above 10%, no stuck `D` process.

## 6. Install and rollback tests

- Install: follow [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md). Success is `INSTALL_OK=1`, `INSTALLED_BOOT_OK=1`, `VERIFY_OK=1`.
- Rollback: confirm Apple still signs 12.5.8 and the IPSW hash matches. After restore, `ideviceinfo` must report `iPad4,1` and `12.5.8`. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).

## 7. Stop rules

Stop and keep logs when:

- the device leaves DFU before pwned/iBSS;
- USB descriptor/config reads time out (`-71`, `-110`, `-90`);
- a Recovery prompt appears (press Ctrl-C, never Enter);
- the checkpoint says `running` with no live process;
- the lock is held by a dead process.

Retry only after a cold power-off, a fresh DFU, and one changed thing.
