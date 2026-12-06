# Agent handoff for the iPad Air lab

Use this document as the starting prompt for DeepSeek or another assistant working in
`/mnt/vault/dev/hardware-lab/ipad-jb`. Read the live state before choosing an action.

> **Handoff snapshot — 2026-12-06 17:08 +07.** The internal install is **not**
> complete. No Apple USB device is attached, no pipeline/installer process is
> running, the lock is free, and the checkpoint is `70-install`
> `failed/interrupted`. The 16:52 watcher bug, the 16:53 auto-retry and the
> 17:06 orphan-watcher bug are fixed in the tree. The new one-prompt/no-retry
> path ran on hardware at 17:03, but the install still failed because no replug
> happened. Read “Verification handoff” below before touching the iPad; preserve
> the 16:52 and 17:03 logs and do not retry in place.

## Objective

Make the first-generation iPad Air Wi-Fi (`iPad4,1`, `j71`, A7, 1 GB RAM) useful
as a responsive, touch-friendly terminal and remote-work client. The current test
artifact is
`/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`,
booted host-backed through Orchard. A stock iOS erase restore and an internal
storage installation are separate tasks requiring explicit authorization for
that action.

**Rollback:** the iPadOS install is optional and may be erased for a full-disk
Linux install. The way back is **IPSW 12.5.8 (16H88) + `idevicerestore`** while
Apple still signs it (`signed=True` as of 2026-12-05); the IPSW SHA-256 is
verified. Do not rely on the current `asp0n1` install. Read
[ROLLBACK-IPADOS.md](ROLLBACK-IPADOS.md) before any erase.

## Current pipeline (Option A)

**Last verified hardware boot:** 2026-12-06 15:28 +07, `mode=disk` with
`ipad-work-arch-disk-v3.img`, run `20261206-152540`. SSH came up after 72 s, root
was `/dev/nbd0p2`, and `systemctl --failed` listed 0 units. Checkpoint
`30-guest-verify status=ok`, `BOOT_OK=1`.

**Current install state (2026-12-06 17:08 +07):** `40-wipe` set `WIPE_OK=1`;
`50-poweroff` and `60-dfu` passed (`POWEROFF_OK=1`, `DFU2_OK=1`). Six
`70-install` attempts reached gaster PATCH, but none completed:

- 16:13/16:17: the Orchard TUI hid the replug prompt; stopped before iBSS.
- 16:25: TUI was isolated, but the fixed 0/1/6/7 s replay did not produce a
  USB replug; Orchard gave up at `05ac:1281`.
- 16:32: at PATCH the device **self-recovered**, then the forced `[0s] unplug`
  made gaster restart RESET/SETUP; the device left DFU during SETUP and Orchard
  fell back to Recovery. This was a script timing bug, not a laptop fault.
- **16:52: the watcher still used a sticky `patch_seen` flag with no
  pwned/iBSS state.** PATCH was at 16:52:47; pwned DFU at 16:52:54; iBSS upload
  started at 16:52:54. The watcher nevertheless printed
  `device is absent: UNPLUG ...` at 16:52:54, 16:52:56 and 16:52:58, during
  iBSS. The cable was replugged during the upload and the installer failed at
  16:52:59 with `recovery send: hardware fault or protocol violation`.
- **16:53: the installer auto-retried by itself.** `ibss-install-pty.sh` fed a
  CR into the PTY every 5 s. After the failure, that CR answered Orchard's
  recovery prompt (`Press Enter to start`), so the installer started another
  attempt and reached a second PATCH at 16:53:57. This violated the
  no-auto-retry rule. The run was stopped at 16:54:39 and the checkpoint was
  recorded as `70-install failed/interrupted`.
- **17:03: the new one-prompt/no-auto-Enter path ran on hardware.** PATCH was
  at 17:03:34. The watcher printed exactly one `device is absent after 1 s`
  ACTION at 17:03:36 and did not repeat it. No replug happened; Orchard reset
  the port three times and gave up at 17:05:22. The installer exited 8, stage
  70 failed, and there was no automatic retry. This validates the new
  no-repeat/no-auto-retry behavior, but it is **not** a completed install.
- **17:06: a watcher orphan held the lock after the stage exited.** The inner
  `tail | while` subshell inherited fd 9. The stage trap killed the outer
  watcher but missed the inner subshell, which stayed in `anon_pipe_read` with
  fd 9 on `state/pipeline.lock`. The orphan was stopped at 17:06:40. The
  watcher now closes fd 9, uses process substitution and is killed by
  `pipeline_kill_tree`; stage 80 uses the same pattern.

**Current live state:** no Apple USB device, no pipeline/installer process,
pipeline lock free, checkpoint `70-install` status `failed` / note
`interrupted` (updated 17:05:23). The iPad is **not** currently in DFU; do a
cold power-off and enter DFU from off before any test. Do not infer 1227 from
the older logs. Preserve the 16:52 and 17:03 logs.

**Code state — partially hardware-tested; no completed install yet:**

- `lib/patch.sh` is now the single PATCH state machine used by stage 70, the
  boot engine and stage 80. It tracks `PATCH_SEEN`, `PATCH_PWNED`,
  `PATCH_IBSS`, `PATCH_REPLUG_PROMPTED` and `PATCH_FAILED`.
- A missing device prompts for **one** replug only before pwned/iBSS, only
  once per PATCH, after a 1 s debounce and a sysfs re-check of 1227/1281. After
  `Now you can boot untrusted images` or `Sending the patched iBSS`, USB drops
  are reported but never prompt. A failed attempt also stops prompting.
- `scripts/ibss-install-pty.sh` no longer feeds Enter/CR into the PTY. Orchard
  can still show its recovery prompt, but it will not auto-restart. Do **not**
  press Enter there; stop with Ctrl-C and recover from a cold DFU.
- `run_stage` now starts the stage as a background pipeline with `<&0` and
  waits for it, so the INT/TERM trap can kill the stage tree. This was verified
  in `/tmp/opencode/signal-test`: the child disappeared and the checkpoint was
  written as `failed/interrupted`.
- The stage 70/80 watchers close fd 9 and use process substitution, so an
  orphaned watcher cannot hold the pipeline lock. Stage 70's trap uses
  `pipeline_kill_tree` on the watcher.
- Offline suite: **144 passed, 0 failed**. `tests/run-all.sh --quick` passed at
  17:07 (`PASS=27 WARN=2 FAIL=0`); the full chain passed at 17:08
  (`PASS=28 WARN=1 FAIL=0`). Counts vary with whether a DFU device is attached;
  the tests never touch the iPad.

The installer has not written a completed system; rollback remains IPSW
12.5.8/16H88 + `idevicerestore`. Install `70-install` -> `90-verify` has still
**not completed on hardware**.

One entry point, one lock, one checkpoint. Boot and internal install are stages
of the same chain; the contract is in
[PIPELINE-OPTION-A-BRIEF.md](PIPELINE-OPTION-A-BRIEF.md), and the operator
commands are in [pipeline/README.md](../pipeline/README.md).

```sh
./pipeline/run.sh                  # boot 00-preflight .. 30-guest-verify
./pipeline/run.sh --list           # works even while another run holds the lock
./pipeline/run.sh --status
ALLOW_INTERNAL=1 ./pipeline/run.sh install   # 40-wipe .. 90-verify
./pipeline/run.sh --cleanup        # stop our engine, restore reversible host state
```

- Boot: `00-preflight`, `10-dfu`, `20-boot`, `30-guest-verify`. `BOOT_OK` is set
  only after SSH and the expected root are verified.
- Install: `40-wipe`, `50-poweroff`, `60-dfu`, `70-install`,
  `80-boot-installed`, `90-verify`. Install refuses to start without `BOOT_OK=1`
  and `MODE=disk`.
- `PIPELINE_ASSUME_YES=1`/`--yes` skips physical-readiness prompts only. Wipe and
  install still require `ALLOW_INTERNAL=1` **and** a typed `ERASE`.
- Only stage `20-boot` calls `scripts/boot-ipad.sh` (a guarded wrapper around
  `pipeline/engine/boot-engine.sh`). Stage `80-boot-installed` starts
  `scripts/orchard-stable.sh launch --ibss` directly and never assumes the
  post-install USB state; when it is unknown it prints
  “đưa iPad về DFU rồi tiếp tục”.
- Debug is read-only: `./debug/all.sh`, then `./debug/state.sh` and the
  stage-specific script from the manifest. Debug never takes the lock. See
  [debug/README.md](../debug/README.md) for which script answers which question.
- Automated non-hardware chain: `./tests/run-all.sh --quick` (syntax + offline
  suite + install preflight; full IPSW hash without `--quick`).

Do **not** call `pipeline/stages/*.sh` directly, and do **not** use
`scripts/install-full-reset.sh` (it is guarded as unverified). The old
`scripts/install/` chain has been removed; there is no second install entry
point.

## Start with evidence

Run these read-only checks from the workspace. An empty process list or USB result is
useful evidence, so run each command independently.

```sh
./pipeline/run.sh --list
./debug/state.sh
./debug/preflight.sh
lsusb -d 05ac:
pgrep -a -x idevicerestore
pgrep -a -x orchard
systemctl is-active usbmuxd.service
cat /sys/bus/usb/drivers_autoprobe
uname -r
readlink -f /run/current-system
ls -lt logs/pipeline 2>/dev/null | head -20
```

For a connected device, capture the current USB product ID and the matching kernel
events. For an active job, identify its PID, arguments, start time, and log before
starting or stopping any work. For an image test, record the exact image path and
read the console header to verify that the requested mode and image were selected.
Check access errors explicitly. A missing device and a sandbox without USB access
are different observations.

| USB ID | What it establishes |
| --- | --- |
| `05ac:1227` | DFU enumeration |
| `05ac:1281` | Apple Recovery enumeration; transient and normal between iBSS/iBEC and m1n1, not a failure |
| `05ac:12ab` | Apple Restore environment enumeration on this iPad |
| `05ac:1014` | Orchard Linux / m1n1 disk gadget (check `bConfigurationValue=1`) |
| No matching ID | The host currently sees no matching Apple USB device |

`12ab` can persist while the setup assistant is running after a restore; use the
screen and a normal-mode query (`ideviceinfo`) together, not the product ID alone,
to distinguish restore environment from a booted iOS. `1281` can also persist if
the iPad is stuck in Recovery: if it does not move on within a few minutes,
power off 10-15 s and enter DFU from off instead of treating it as fatal.

## Verification handoff — 2026-12-06 17:08

The watcher and no-auto-Enter changes were made **after** the 16:52 hardware
failure and were partially exercised at 17:03 (one prompt, no auto-retry), but
no install has completed. Another agent should verify in this order.

### 1. Read-only live state (never write, never take the lock)

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./pipeline/run.sh --list
./debug/state.sh
./debug/processes.sh
lsusb -d 05ac:
grep -E '^(STAGE|STATUS|NOTE|UPDATED)=' state/pipeline-state.env
pgrep -af '[p]ipeline/run.sh|[7]0-install|[i]bss-install|[o]rchard-patched install' || echo no-procs
```

Stop if `lock: HELD`, any process remains, or the checkpoint says `running`
without a live process. Preserve the old log before retrying.

A failed stage must leave the lock **FREE**. If it says `failed` but the lock is
still `HELD`, find the process holding fd 9 before doing anything else:

```sh
for p in $(pgrep -f '[p]ipeline/stages/.*\.sh'); do
  ls -l "/proc/$p/fd" 2>/dev/null | grep -q 'pipeline.lock' && echo "lock holder: $p"
done
```

The 17:06 orphan was exactly this case (inner watcher subshell in
`anon_pipe_read`). Stop it only after reading `ps` and its log.

### 2. Code review checklist

- `lib/patch.sh`: no replug ACTION after pwned/iBSS; one prompt per PATCH;
  1 s debounce; sysfs re-check of 1227/1281; failure suppresses prompts.
- `pipeline/stages/70-install.sh`, `pipeline/engine/boot-engine.sh` and
  `pipeline/stages/80-boot-installed.sh`: all call `patch_watch_line`; no
  leftover `[0s]`/`[1s]`/`[6s]`/`[7s]` countdown.
- `scripts/ibss-install-pty.sh`: no `seq 1 180` CR feeder, no `printf '\r'`;
  `script` still closes inherited lock fd 9.
- `pipeline/lib.sh` `run_stage`: background pipeline with `<&0`, `wait`, and
  `pipeline_kill_children` in the signal trap.

### 3. Host-only verification

```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh \
  pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh tests/*.sh
./tests/run-all.sh --quick
./tests/run-all.sh
```

Expected: 144 passed; the chain result is PASS. `PASS/WARN` counts depend on
whether a DFU device is attached. If these fail, do not touch the iPad.

### 4. Hardware verification only after 1–3 pass

Preconditions: exactly one `05ac:1227`, writable DFU node, cold DFU entered from
off, no `05ac:1281`/`1014`, battery adequate, Apple still signs 12.5.8/16H88,
and no lock/process. Then:

```sh
sudo -v
ALLOW_INTERNAL=1 ./pipeline/run.sh install --from 70-install
```

At PATCH, act only on the USB-state ACTION:

- `device self-recovered` / `device is back in DFU` → do not unplug.
- `device is absent after 1 s` → unplug/replug **once**.
- `pwned DFU reached` / `iBSS/m1n1 upload started` → stay connected; USB drops
  are expected.
- If the installer shows a recovery prompt or the stage says it failed →
  **press Ctrl-C; do not press Enter**, preserve the logs, power off, and enter
  a cold DFU. Do not retry in place.

Success evidence: `pwned DFU reached`, `iBSS/m1n1 upload started`, installer
writes, stage 70 sets `INSTALL_OK=1`, stage 80 reaches `05ac:1014` and SSH, then
stage 90 sets `VERIFY_OK=1`.

### 5. Evidence to capture before any retry

```sh
lsusb -d 05ac:
dmesg --ctime | tail -100
ls -lt logs/pipeline/<run-id>/ | head
```

Keep the stage log (`7-70-install-*.log`), the TUI console
(`70-install-console-*.log`), the PTY log (`70-install-pty-*.log`) and the
Orchard run log (`logs/install-pty-*.log`). The latest evidence set is:

- `logs/pipeline/20261206-152540/7-70-install-170306.log`
- `logs/pipeline/20261206-152540/70-install-console-170320.log`
- `logs/pipeline/20261206-152540/70-install-pty-170320.log`
- `logs/install-pty-20261206-170321.log`

The earlier 16:52 set (`7-70-install-165226.log`, `install-pty-20261206-165239.log`)
is also preserved.

The iOS setup screen or a working normal-mode device query is separate evidence of
a successful boot.

## USB port correlation — 2026-12-06 17:40 (hypothesis, one variable to test)

The kernel log (`journalctl -k`) shows the DFU device moved from port `1-1` to
port `1-2` at 17:00:11, between the 16:53 and 17:03 attempts:

- Every enumeration from 15:26 to 16:53 was on `1-1`. The two attempts that
  reached `PWND:[gaster]` (15:26:49 and 16:52:53) were both on `1-1`.
- Every enumeration from 17:00:11 on (17:03, 17:21, 17:22) was on `1-2`. None
  reached `PWND`.
- In the 17:22 attempt the device answered its device descriptor after the
  replug, then failed configuration reads (`-71`, `-110`, `-90`) until the hub
  gave up at 17:23:43. In the 15:26 success the same `-110` appeared once and
  `PWND` followed 0.3 s later.

Update 17:45: the 17:43 attempt ran on a **third** port, `7-1` (bus 7, another
xHCI controller), after the operator moved the cable. It failed the same way:
PATCH at 17:43:08, self-recovered 1227, then `-110` config reads and repeated
descriptor timeouts, no `PWND`. Notably `apple_mfi_fastcharge` never bound in
this attempt, so the MFi driver is also excluded for this run. The port is
**not** the discriminator (three ports, one controller difference). Remaining
variables, in order: the cable, a host reboot to reset xHCI, and battery
level before entering DFU.

This is a correlation, not a proven cause: the 16:11–16:40 `1-1` attempts did
not reach `PWND` either, for script reasons. The next hardware attempt should
change **only** the port (back to the one that enumerates as `1-1`) and look
for `PWND:[gaster]` in the kernel log. If `1-1` reaches `PWND` again, record
the physical port and keep it; if it does not, the port is not the
discriminator and the next variable is the cable.

# Post-reboot DFU test runbook — 2026-12-06 18:05 (orchard upgraded)

The host will be rebooted to reset xHCI after multiple DFU enumeration
storms. Everything up to the DFU test is already prepared offline:

- **orchard CLI upgraded 0.3.16 → 0.3.20** (newest released tools build,
  `orchard-linux-x86_64` SHA-256 `4b9b8692…a329` verified against the
  release `SHA256SUMS`). The old binary is kept as
  `~/.local/bin/orchard-0.3.16.prev`; `orchard-stable.sh` re-patches the
  udev path automatically (already done: `orchard-patched` is 0.3.20).
- `orchard-disklog` (the disk-boot recovery payload) is still 0.3.15; the
  boot route keeps it for now so the install and boot routes stay on
  separate binaries.- `orchard-disklog` upgraded to a **0.3.20 build** at 18:20, so both routes
  now run the same exploit generation:
  - source: `OrchardLinux/tools` tag `v0.3.20` (`e19b006e34af`);
  - patch: `patches/orchard-disklog-0.3.20.patch` — restores the global
    `--log` flag (the boot engine needs a known path to tail), starts the
    run log in `launch --disk` with `capture_stderr(true)` (the 0.3.16 bug
    documented in `docs/DISK-LAUNCH-LOG-FIX.md`), and moves the udev rule
    to `/run` for NixOS;
  - binary: `~/.local/bin/orchard-disklog`, SHA-256
    `c4e2a4b1b622e7ef27d70918f78f3eeb4bd89554cba8148aa01fd2bee48fc272`;
  - rollback: `~/.local/bin/orchard-disklog-0.3.16.prev`.
  Smoke-tested offline: `launch --disk <v3 image> --list --log` prints the
  entry and writes the run log; the wrapper no longer re-patches a binary
  that already has the `/run` path.
- Stage 70's `ibss-install-pty.sh` uses `orchard-stable.sh install`, so the
  install route runs the new CLI automatically.

## After the reboot, before any DFU attempt

1. ~~`./scripts/orchard-stable.sh setup usb`~~ **Done at 18:02, before the
   reboot** (the 0.3.20 rule now lives in
   `/run/udev/rules.d/70-orchard-installer.rules`, doctor: USB access and
   usbmuxd both `ready`, test chain `PASS=27 WARN=2 FAIL=0`). After the
   reboot `/run` is wiped, so **this step must be repeated once**.
2. `./scripts/orchard-stable.sh doctor` — `USB access` and `usbmuxd` must
   both be `ready`.
3. `./pipeline/run.sh --status` — checkpoint must be intact
   (`BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK`), lock FREE.

## The changed variables for the next attempt

Attempt 1 keeps the current cable and changes only the CLI (0.3.16 →
0.3.20). If PATCH still fails to reach `PWND`, attempt 2 changes only the
cable (official troubleshooting: the Apple USB-C→Lightning cable often
does not come back after checkm8 — exactly the observed failure).
Battery: charge from a wall charger before the attempt if it is low.

## Replug timing and the 1014 gadget — read this before any retry

The 7.3.7 kernel correlation was a **false lead**. `-110` is transient and
appears on 7.3.6 too (boot `-5`, Dec 4 05:52; the same boot reached pwned DFU at
06:58). The 18:37/18:56 runs on 7.3.6 reached PATCH/PWND when the replug was
timed correctly. The real pwn discriminator is: PATCH → "Unplug and replug" →
replug inside ~15 s → clean `PWND:[gaster]`. Link quality is marginal; SETUP
attempts vary from 35 to 1650.

After m1n1, the iPad is `05ac:1014 Orchard Linux`. In the current `--minimal`
runs (`autoprobe=0`) the gadget is **unconfigured**: `bConfigurationValue`
empty, `bNumInterfaces` empty, all `1-2:*` interfaces `driver=none`. The guest
NBD client then flaps every 0.5 s and no `cdc_ncm` appears. `--baseline`
(`autoprobe=1`) is required for the 1014 disk stage; the pwn stage can work with
either setting.

- 19:14: the in-place bind (`echo 1 > autoprobe; echo 1-2 >
  /sys/bus/usb/drivers/usb/bind`) **fixed** the flap: `bConfigurationValue=1`,
  `cdc_ncm`/`cdc_acm`/`usbfs` bound, no more `connection dropped`.
- The guest then booted: NBD attach at 999.07 s, root mount at 1000.23 s, SSH at
  19:19. The live guest is `peng-pad` (Arch Linux ARM, kernel
  `7.3.0-rc1-orchard-apple-4k`), host NCM `172.16.42.2/30`, guest
  `172.16.42.1/30`.
- 19:37–19:48: reran the 2026-12-04 `hwcheck-stress` suite on `peng-pad`;
  **PASS** (CPU/RAM/storage hashes, 34 °C max). NBD 28–33 MB/s, SSH ~23 MiB/s,
  `grim` ~0.3 s, GPU still unavailable, userspace boot 9.757 s. The kernel time
  is skewed by the 999 s NBD wait. See [Benchmarks](BENCHMARKS-20261205.md).
[Evidence and procedure](KERNEL-7.3.7-REGRESSION.md)

## Last verified checkpoint, 2026-12-05

- The 17:22 stock restore reached `Status: Restore Finished` and `DONE` at 17:27.
  After a force restart the iPad showed the Hello/setup screen, and `ideviceinfo`
  returned `iPad4,1` / `12.5.8` / `DLXLQ3CAF4YH`, so **normal iOS boot is verified**.
  The USB product ID remained `05ac:12ab` during setup, but usbmuxd/lockdownd
  answered; do not use the product ID alone to call it restore mode.
  `drivers_autoprobe` read `0` at the check; restore it to `1` for normal host use.
  [Restore log](../logs/idevicerestore-20261205-172216.log#L332)
- The 16:29, 16:36, and 16:40 runs selected `mode=reference`, which launches the
  installed system. Earlier disk runs selected the old offline debug image. The
  old `arch` shortcut pointed at a low-memory image; that shortcut was removed
  with the direct `boot-ipad.sh` path. The current pipeline has one verified
  default: `out/ipad-work-arch-disk-v3.img`. Explicit `--image` is allowed but
  never substituted silently.
  [16:40 console](../logs/boot-ipad-20261205-164003.out#L36)
- The 17:42 low-memory disk run, after the verified iOS restore, still failed at
  the pwned-DFU re-enumeration: PATCH `ret: true`, the device returned DFU for
  0.4 s, then dropped; kernel `-110`/`-90`. It selected the correct image but
  used Orchard 0.3.15 (`orchard-disklog`); the 06:58 install and 14:24 reference
  used 0.3.16. The binary test was done at 17:47 and also failed. The next
  variable is replug timing and the 1014 gadget configuration; the kernel is a
  false lead.
  [17:42 log](../logs/boot-ipad-20261205-174242.log)
- The 17:47/17:48 stock 0.3.16 `--disk` run also failed: `1227` → `-110` at
  17:48:51 and 17:48:57 → `12ab` at 17:49:19; no iBSS. Its runlog is empty
  (stock `--disk` does not open one), so compare stdout with the kernel log by
  timestamp. This changes the binary but not the `--disk` route; one run does
  not isolate the binary. All of these runs were on 7.3.7, but 7.3.6 runs also
  failed; the kernel is not the discriminator.
  [17:48 console](../logs/boot-ipad-20261205-174713.out)
- Live at 17:51: iPad enumerates as `05ac:12ab`, usbmuxd is inactive, and
  `drivers_autoprobe` is 1. `ideviceinfo` not answering is expected without
  usbmuxd; start it before treating that as an iOS failure.
- Live at 17:55: usbmuxd active and `ideviceinfo` returns `iPad4,1` / `12.5.8` /
  `DLXLQ3CAF4YH` on the same `12ab` enumeration. A transient `No device found!`
  at 17:52 was not a failed iOS boot. `12ab` alone is ambiguous; lockdownd is
  the evidence.
- 18:37/18:56 on 7.3.6: the replug guidance got past PATCH to
  `PWND:[gaster]` → iBSS/iBEC/m1n1 → `05ac:1014 Orchard Linux`. The disk stage
  then flapped because the 1014 gadget was unconfigured (`autoprobe=0`); no
  `cdc_ncm` appeared. Also see the top section.
  [18:37 low-memory](../logs/boot-ipad-20261205-183749.log)
  [18:56 v3](../logs/boot-ipad-20261205-185625.log)
- Earlier Arch v3 reached a text console once. USB networking and serial console
  were unverified, and a later run had a stuck write to the host-backed NBD disk.
  That happened after Linux started. The v3 console boot was on 7.3.6; later
  7.3.6 runs also failed, so the kernel is not the cause.
  [Earlier v3 failures, F31](FAILURES.md)
  [USB timeline](../logs/experiment-kernel-20261205-163349.log#L23)
- The exact low-memory image passed filesystem and checksum checks. Its 1 GB QEMU
  guest activated zram, reached multi-user mode, and served SSH over a simulated
  link. QEMU timed out waiting for `/boot`. The physical iPad has yet to validate
  this image, its USB networking, touch keyboard, responsiveness, heat, or battery
  drain. [Build manifest](../build/arch-distro/low-memory/manifest.json)

## Keep attempts traceable

1. Keep one operator and one launcher per device. Preserve the original console
   and run logs and use a fresh timestamped path for every attempt. Never truncate
   or unlink an active log. Two launchers previously competed for the iPad while
   one of their logs was removed. [Incident record, section 3.2](ORCHARD-REFERENCE-FLOW.md)
2. Locate the last successful stage before interpreting the failure. Keep stock
   restore, USB enumeration, Linux boot, host-backed storage, SSH, and desktop
   performance distinct. `PATCH ret: true` is an intermediate exploit stage, not
   proof that USB recovered; the distinguishing milestone is the device staying
   enumerated and the log advancing to sending iBSS. A `SIGTERM` records process
   termination and can follow an earlier failure. A USB descriptor timeout shows
   where enumeration failed and leaves the underlying cause open.
3. Monitor an active restore through its terminal status. A quiet log during bulk
   transfer, verification, or keybag creation can still be normal progress. Sample
   process, USB, and log state before declaring a stall. Wait for evidence of
   normal iOS boot before reporting that iOS started.
4. Change one variable per attempt and record it: `uname -r`, NixOS generation,
   Orchard binary/version, image hash, DFU serial, and autoprobe/MFI state. The
   successful baselines used install (06:58) or reference (14:24); `--disk` runs
   differ in route and often in binary, so state both. A single run cannot "rule
   out" a factor or establish a root cause: write "this change did not resolve
   it under these conditions" and which observation would distinguish the next
   hypothesis. If the runlog is missing (stock `--disk`), compare stdout with
   the kernel log by timestamp. The kernel was the uncharted variable in the
   2026-12-05 dead end; log it before every launch.
5. Retry when a precondition changed or a specific observation can distinguish
   plausible causes. Record that variable and the expected observation before the
   retry. If neither exists, stop repeating the operation and report the missing
   evidence. Keep error strings verbatim and label hypotheses as such.
6. Make authorized read-only checks and offline verification directly. Ask for a
   physical action only when live state requires it. Obtain explicit authorization
   before erasing, flashing, or installing to internal storage. Keep passwords and
   PINs out of logs and handoffs.

## Measure the outcome on hardware

After a confirmed Arch boot, record the exact image, session, renderer, power
source, and brightness. Capture an idle sample after settle and repeat during
typing, scrolling, and an SSH session. Record available RAM, zram use, swap
activity, CPU idle and I/O wait, top processes, and battery temperature where
exposed. Test touch, keyboard show/hide, and SSH directly. Keep QEMU measurements
separate from hardware measurements.

The previous Omarchy session went from 127 MiB available and 866 MiB of swap in use
to 533 MiB available and 335 MiB of swap in use after closing Omarchy Activity,
Firefox, and Quickshell. Its final sampled CPU idle was 96%. Use this as historical
evidence for a lighter desktop. Compare the new image against fresh measurements
under a comparable workload. [On-device comparison](../logs/hwcheck-compare-20261204-075240.log#L3)

## Report back

Give the live USB mode, active process or completed result, exact artifact, last
confirmed milestone, and first unresolved failure. Link the primary log with a
timestamp or line number. Say which checks ran on the iPad and which ran offline.
End with the next action or the specific evidence that blocks it.
