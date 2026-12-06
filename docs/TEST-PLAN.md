# Test plan

Three layers, in increasing cost: offline tests on the host, guest tests
inside QEMU or a RAM payload, and physical tests on the iPad. Never let an
offline test touch the device.

## 0. Rules

- One change per attempt; record it before running.
- Keep every log from a failed attempt.
- Separate "the device enumerated" from "the system booted" from "the system
  is usable". They are different milestones.
- A test that needs the iPad is only valid on the iPad, not in QEMU.

## 1. Offline host tests (no USB)

```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh \
  pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh tests/*.sh
./tests/run-all.sh --quick     # syntax + 144-test offline suite + install preflight
./tests/run-all.sh             # also hashes the 2.8 GB IPSW
./debug/image.sh --hash        # image size + SHA-256
./debug/state.sh               # checkpoint, gates, lock
```

Expected: `PASS` with warnings only, 144 offline tests passing, image hash
matching `SHA256SUMS-v3`, lock free when idle.

## 2. Guest and image tests

- **QEMU:** boot the Arch image as a disk; confirm multi-user, zram, SSH over
  a simulated link, desktop start, and no failed units.
- **RAM payload:** `./scripts/orchard-stable.sh run hardware-check --device
  j71 --ibss --wait 300 --busy-cpu` puts a payload in RAM without writing
  NAND. Use it to inspect `/dev/asp0n1`, mount partitions read-only, or check
  kernel drivers.
- **Warm restart:** `orchard-warm-restart` from a RAM payload returns to the
  installed system without DFU.

## 3. Boot chain (hardware)

Preconditions: cold DFU from off, exactly one `05ac:1227`, writable node, no
`1281`/`1014`, charged battery, no lock/process.

```sh
./pipeline/run.sh --from 10-dfu
```

**Hardware result.** 2026-12-06 20:21: the disk-mode chain passed all five
checks below on the iPad (run `20261206-152540`). Setup and evidence are in
[AGENT-PROMPT-IPAD-BOOT.md](AGENT-PROMPT-IPAD-BOOT.md). Two more cold boots and
the warm-restart test remain before calling the chain reliable.

Acceptance, in order:

1. gaster reaches `PATCH` and then `PWND:[gaster]` in the kernel log.
2. `Now you can boot untrusted images` and iBSS/m1n1 upload start.
3. `05ac:1014` appears and is configured.
4. SSH answers, root is `/dev/nbd0p2` (disk mode) or `/dev/asp0n1p2`
   (installed), and `systemctl --failed` lists nothing.
5. `BOOT_OK=1`.

Repeat a cold boot at least three times before calling the chain reliable.

## 4. Hardware checks after a boot

| Area | Check | Pass |
| --- | --- | --- |
| Display | `grim`, resolution 1536×2048 | Screenshot saved |
| Touch | tap, drag, on-screen keyboard | Input reaches apps |
| Wi-Fi | `nmcli` connect to a known AP | Association + DHCP |
| Bluetooth | `bluetoothctl` scan/pair a keyboard | Pair and type |
| Audio | play a tone, record 5 s | Non-zero peak |
| Power | `upower`/sysfs battery, temperature | Stable, not draining under charge |
| USB | NCM ping + SSH, serial console | Both work |
| Storage | write/read 128 MiB + fsync | Hashes match, no stall |
| Suspend | idle 10 min, lid/keyboard wake | No hang, no unexpected suspend |

Record the image path, kernel version, session, renderer, power source, and
brightness with every measurement.

## 5. Performance baseline

- `free -m`, `zramctl`, `swapon`, `/proc/pressure/*`, `vmstat 1`.
- `ps -eo pid,pcpu,rss,comm --sort=-rss`.
- Cold/warm boot time, DFU success rate.
- SSH latency (10× `ssh -c true`), throughput, remote-GUI latency.
- Battery %/hour at idle and under remote work; temperature.
- Idle target: no browser, RAM < 300 MB, swap < 200 MB, CPU idle > 95%, no
  `kswapd0` above 10%, no process stuck in `D`.

## 6. Install test (destructive)

Follow [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md). Success is
`INSTALL_OK=1`, then `INSTALLED_BOOT_OK=1` (SSH from the installed system),
then `VERIFY_OK=1` (root partition, `ID=omarchy`, systemd health).

## 7. Rollback test

Before any destructive run, confirm Apple still signs 12.5.8 and the IPSW
hash matches. After a restore, `ideviceinfo` must answer with `iPad4,1` /
`12.5.8`. See [ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md).

## 8. Stop conditions

Stop the attempt and preserve logs when:

- the device leaves DFU before pwned/iBSS;
- USB descriptor reads start timing out (`-71`, `-110`, `-90`);
- the installer offers a recovery prompt (Ctrl-C, never Enter);
- the checkpoint says `running` with no live process;
- the lock is held by an orphan.

Retry only after a cold power-off, a fresh DFU, and one changed variable.
