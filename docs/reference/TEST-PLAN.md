# Test plan

Three layers, cheapest first: offline tests on the host, guest tests in QEMU or a RAM payload, and physical tests on the iPad. Never let an offline test touch the device.

## 0. Rules

- One change per try. Write it down before you run.
- Keep every log from a failed try.
- Treat these as separate steps: the device shows up, the system boots, the system is usable.
- A test that needs the iPad only counts on the iPad, not in QEMU.

## 1. Offline host tests (no USB)

```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh \
  pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh tests/*.sh
./tests/run-all.sh --quick     # syntax + 177-test offline suite + install preflight
./tests/run-all.sh             # also hashes the 2.8 GB IPSW
./debug/image.sh --hash        # image size + SHA-256
./debug/state.sh               # checkpoint, gates, lock
```

Expected: `PASS` with warnings only, 177 offline tests pass, image hash matches `SHA256SUMS-v3`, lock is free when idle.

## 2. Guest and image tests

- **QEMU:** boot the Arch image as a disk. Confirm multi-user, zram, SSH over a fake link, desktop start, and no failed units.
- **RAM payload:** `./scripts/core/orchard-stable.sh run hardware-check --device j71 --ibss --wait 300 --busy-cpu` puts a payload in RAM without writing NAND. Use it to look at `/dev/asp0n1`, mount partitions read-only, or check kernel drivers.
- **Warm restart:** `orchard-warm-restart` from a RAM payload returns to the installed system without DFU.

## 3. Boot chain (hardware)

Needs: cold DFU from off, exactly one `05ac:1227`, writable node, no `1281`/`1014`, charged battery, no lock or process.

```sh
./pipeline/run.sh --from 10-dfu
```

**Hardware result.** 2026-12-06 20:21: the disk-mode chain passed all five checks below on the iPad (run `20261206-152540`). Setup and evidence are in [AGENT-PROMPT-IPAD-BOOT.md](AGENT-PROMPT-IPAD-BOOT.md). Two more cold boots and the warm-restart test remain before the chain counts as reliable.

Script fixes on 2026-12-18 (default manual 0/1/6/7 countdown with Home-hold instructions, Orchard port reset disabled in manual mode, watchers/poll/helper pinned to housekeeping CPU 0, 1 s polling) pass the offline suite; they have not yet been tested on hardware. The next cold-DFU boot is the first hardware check of these fixes.

Pass order:

1. gaster reaches `PATCH` and then `PWND:[gaster]` in the kernel log.
2. `Now you can boot untrusted images` shows. iBSS/m1n1 upload starts.
3. `05ac:1014` appears and is set up.
4. SSH answers. Root is `/dev/nbd0p2` (disk mode) or `/dev/asp0n1p2` (installed). `systemctl --failed` shows nothing.
5. `BOOT_OK=1`.

Repeat a cold boot at least three times before you call the chain reliable.

## 4. Hardware checks after a boot

| Area | Check | Pass |
| --- | --- | --- |
| Display | `grim`, resolution 1536×2048 | Screenshot saved |
| Touch | tap, drag, on-screen keyboard | Input reaches apps |
| Wi-Fi | `nmcli` connect to a known AP | Association + DHCP |
| Bluetooth | `bluetoothctl` scan and pair a keyboard | Pair and type |
| Audio | play a tone, record 5 s | Signal above zero |
| Power | `upower` or sysfs battery and temperature | Stable, not draining on charge |
| USB | NCM ping + SSH, serial console | Both work |
| Storage | write and read 128 MiB + fsync | Hashes match, no stall |
| Suspend | idle 10 min, lid or keyboard wake | No hang, no stray suspend |

Write down the image path, kernel version, session, renderer, power source, and brightness with each result.

## 5. Speed baseline

- `free -m`, `zramctl`, `swapon`, `/proc/pressure/*`, `vmstat 1`.
- `ps -eo pid,pcpu,rss,comm --sort=-rss`.
- Cold and warm boot time, DFU hit rate.
- SSH latency (10× `ssh -c true`), throughput, remote-GUI latency.
- Battery percent per hour at idle and under remote work. Temperature.
- Idle target: no browser, RAM < 300 MB, swap < 200 MB, CPU idle > 95%, no `kswapd0` above 10%, no process stuck in `D`.

## 6. Install test (deletes everything)

Follow [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md). Success is `INSTALL_OK=1`, then `INSTALLED_BOOT_OK=1` (SSH from the installed system), then `VERIFY_OK=1` (root partition, `ID=omarchy`, systemd health).

## 7. Rollback test

Before any delete step, confirm Apple still signs 12.5.8 and the IPSW hash matches. After a restore, `ideviceinfo` must answer with `iPad4,1` and `12.5.8`. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).

## 8. Stop rules

Stop the try and save logs when:

- the device leaves DFU before pwned/iBSS;
- USB descriptor reads start timing out (`-71`, `-110`, `-90`);
- the installer shows a recovery prompt (Ctrl-C, never Enter);
- the checkpoint says `running` with no live process;
- the lock is held by a dead process.

Retry only after a cold power-off, a fresh DFU, and one changed thing.
