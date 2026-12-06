# Agent handoff — iPad Air 1 boot chain

Last updated: **2026-12-07 02:10 +07**.

## Objective

Device name: **peng-pad**. The only hard requirement is that **DFU stays
reachable**, because DFU is how Linux is installed or changed. iPadOS is gone
and will not be restored; there is no iPadOS fallback requirement.

Get a reliable boot chain on the iPad Air 1 (`iPad4,1`, `j71`) using the
official Orchard/Omarchy exploit path, then:

1. Install **Omarchy A 0.4.10** to internal storage through the official
   `orchard install` flow.
2. Boot the **self-built Arch image** from the host with `launch --disk` and
   compare it with Omarchy.

The boot chain must work before any distro work continues.

## PROVEN BOOT CHAIN — 2026-12-06 20:21 +07, do not change

The `mode=disk` boot chain completed on hardware:

- PWND at 20:20:13 (`Now you can boot untrusted images`), iBSS/iBEC/m1n1 sent.
- `05ac:1014` at 20:20:22, SSH up, root `/dev/nbd0p2`,
  `systemctl --failed` = 0, `BOOT_OK=1`, stage `30-guest-verify ok`.
- Run `20261206-152540`; evidence:
  `2-20-boot-201938.log`, `orchard-20261206-201939.log`,
  `3-30-guest-verify-202022.log`.

The setup that worked, **keep it exactly**:

1. `orchard-disklog` = verified 0.3.15 build, SHA-256
   `beb8d7a1c4c3f9d67d89fdbf46b8fd583627db41d5c4f82bcab89ae91e73d939`.
2. The **install route uses the same binary**: `ibss-install-pty.sh` now
   exports `ORCHARD_PATCHED=$HOME/.local/bin/orchard-disklog` when it is not
   already set. The 20:30 install failed with `orchard-patched` 0.3.20
   (SETUP won in 1 attempt, no PWND); the 20:21 boot used 0.3.15.
3. `ORCHARD_GASTER_ABORT_MAX` unset (default 0).
4. Port reset keeps Orchard's upstream default (10 s, up to 3 attempts).
   Official docs: "When the device doesn't come back ... orchard switches its
   USB port off and on again, 10 seconds after it dropped"; `0` disables it.
   The 20:21 success had this enabled. Udev triggers are narrowed to
   `idVendor=05ac`, so a profile apply does not re-enumerate the mouse,
   keyboard, camera, etc. No `PATCH_TIMING=auto`.
5. Manual countdown: `[0s] UNPLUG NOW`, `[1s] PLUG BACK NOW`,
   `[6s] UNPLUG AGAIN NOW`, `[7s] PLUG BACK NOW`; then hands off.
6. This run used USB path `1-2`; the port was not the cause.

Measured detail: `SETUP` won with `0 bytes went out`, so the byte count is not
a success signal. The decisive action was the second physical replug at
`[6s]/[7s]`; PWND appeared ~5.5 s after it. Earlier hypotheses (bytes, port,
abort window, auto port reset) are superseded by this run.

Do not change the watcher timing, the disklog binary, or the abort/env
settings for the boot route.

## 2026-12-07 — checkra1n route and the unconfigured DFU device

The gaster/ibss route kept failing at PATCH (`SETUP won … 0 bytes`, then
`-110` configuration-descriptor timeouts). The install route can use
`ORCHARD_BOOT_ROUTE=checkra1n` instead (checkra1n → PongoOS → m1n1); A7 has
no palera1n route.

At 01:55 the iPad was in a cold DFU that enumerated as `05ac:1227` with an
**empty `bConfigurationValue`** and no driver. checkra1n cannot open that
state, so every 120 s attempt ended with "Waiting for DFU mode devices".
`./debug/dfu.sh` now reports this and asks for a power cycle (commit
`c104883`).

At 01:59:51 selecting configuration 1 through usbfs
(`USBDEVFS_SETCONFIGURATION`; no root needed, the Orchard udev rule gives the
logged-in user the node) made checkra1n start at once:

- 02:00:02 checkm8 → `Checkmate!`, download mode, `Booting PongoOS…`, exit 0.
- The download-mode device (`YOLO:checkra1n`) came back **unconfigured too**,
  so the Pongo upload was refused and the iPad re-appeared as Recovery
  `1281`; Orchard reported `Pongo did not appear on USB` at 02:02:07.

`scripts/usb-dfu-configure.py` does that configuration for every `1227` that
appears; `scripts/ibss-install-pty.sh` starts it before Orchard and stops it
on exit (commit `b0b16fe`). Next attempt: cold DFU, `./debug/dfu.sh` must say
`DFU configured: bConfigurationValue=1`, then run checkra1n and watch for
`05ac:4141` (Pongo) instead of `1281`.

Never start checkra1n on an unconfigured DFU device: it waits 120 s per
attempt and never reaches the exploit.

### 02:37 — checkra1n with its built-in Pongo: also fails

To rule out Orchard's Pongo image, checkra1n 0.1337.3 ran once with its own
Pongo (no `-k`; log `logs/pongo-builtin-20261207-023702.log.pty`). It reached
`Checkmate!`, download mode and `Booting PongoOS…`, then the iPad came back as
Recovery `1281` instead of Pongo `4141`. **The checkra1n route is closed**:
checkm8 works on this A7, the handover to Pongo does not. 0.1337.0's "Fix A7
on Linux hosts" does not cover this host/flow.

### 02:41 — ibss again: pwn did not take

Cold DFU, configured; the watcher's 0/1/6/7 countdown was followed.
`SETUP won after 77 attempts, 0 bytes`, `SPRAY`, `PATCH`. At the second unplug
the iPad came back as Recovery `1281` (`IBFL:1D`, iBoot 1704.10) and stayed
there through three port resets (the first at 12.1 s, on time). The run ended
with `gaster: tool interrupted by signal 2` at 33 s. The port reset itself was
healthy this time; the BootROM was already booting iBoot, so there was no
PWND state to keep.

Host uptime at this point: booted 19:15, so 7+ h and dozens of port resets
since the 20:21 success. The documented untried variable is a host reboot
(fresh xHCI state).

## Live state (read before touching anything)

```sh
cd /mnt/vault/dev/hardware-lab/peng-pad
./pipeline/run.sh --status
./debug/state.sh
./debug/processes.sh
./pipeline/run.sh --list
lsusb -d 05ac:
grep -E '^(STAGE|STATUS|NOTE|UPDATED)=' state/pipeline-state.env
journalctl -k --since '-15 min' | grep -E 'usb [0-9]-[0-9.]+|PWND'
```

Facts as of the timestamp above:

- The iPad is in **Recovery `05ac:1281`** after the 02:41 ibss attempt; it
  must be powered off and put into a cold DFU before the next attempt.
- No pipeline, installer, or Orchard process is running. Pipeline lock is FREE.
- Checkpoint: `70-install` `failed` / `exit 8`. The host has not been rebooted
  since 19:15; a reboot before the next attempt is the next variable.
- Gates intact: `BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK`. Internal storage is
  wiped; there is no OS on the iPad.
- Host: NixOS, kernel 7.3.7, `drivers_autoprobe=1`, `usbmuxd` inactive.

## Where the chain used to stop (historical)

Every attempt today reached gaster `PATCH` and then failed to reach
`PWND:[gaster]`. After the exploit the iPad answers its device descriptor but
times out on configuration reads (`-71`, `-110`, `-90`), and the hub eventually
gives up.

| Attempt | Port | Orchard | Result |
| --- | --- | --- | --- |
| 15:26 | `1-1` | 0.3.16 disklog | `PWND`, booted, SSH in 72 s |
| 16:52 | `1-1` | 0.3.16 disklog | `PWND`, iBSS sent, replugged mid-upload → failed |
| 17:03 | `1-2` | 0.3.16 disklog | no `PWND`, installer gave up |
| 17:22 | `1-2` | 0.3.16 patched | no `PWND`, replug got no usable device |
| 17:43 | `7-1` | 0.3.16 disklog | no `PWND`, slow descriptor timeouts |

What this rules out and what is left:

- **Ruled out:** USB port (three ports, two controllers), MFi driver (it did
  not bind in the 17:43 run), pipeline/replug scripting (the watcher behaved
  correctly).
- **Remaining variables, in order:** cable (official troubleshooting says the
  Apple USB-C→Lightning cable often fails to come back after checkm8), host
  xHCI state (reboot), battery level.

The successful 15:26 run had gaster `SETUP won after 4651 attempts` with up to
1728 bytes out. The failures won after 410 (17:22) and 46 (17:43) attempts with
0 bytes out. That difference is recorded as a hypothesis only.

## 2026-12-06 19:25 — orchard 0.3.20 attempt (failed at PWND)

The first attempt with orchard 0.3.20 ran on port `1-1` (the port of the only
successful boot) after a host reboot. It failed the same way as the 0.3.16
runs:

- PATCH at 19:25:16, device re-enumerated once, then vanished.
- The replug ACTION fired at 19:25:18; after that the kernel logged
  `unable to read config index 0 descriptor/start: -110`, then `-71`, then
  repeated descriptor timeouts.
- No `PWND:[gaster]` line in the kernel log. gaster was interrupted at
  19:25:59; stage 20 failed.
- `orchard-20261206-192453.log` ends at
  `Unplug and replug the device now (at least 2 times)` → `ret: true`, then the
  device is gone. No iBSS.

Correction 20:15: the port was **not** correctly ruled out. Both successes
that reached PWND (15:26 and 16:52) enumerated on `1-1`. Every failure since
17:00 enumerated on `1-2`, and the 17:43 try was on `7-1` (another
controller). After the reboot, attempts at 19:59, 20:02, 20:05, and 20:10 all
ran on `1-2` again; none reached PWND and each showed descriptor timeouts
(`-110`) right after the replug.

The one post-reboot `1-1` attempt (19:25) used the unproven 0.3.20 disklog
plus the 1-second replug prompt, so it does not clear the port. The verified
setup (disklog `beb8d7a1`, 0/1/6/7 countdown, abort 0) has not been tried on
`1-1` yet. The next attempt must move the cable to the port that enumerates
as `1-1` and verify the path before starting.

The operator reports that `1-1` is physically unavailable (locked), so `1-2`
must be used. Port is therefore not actionable.

### The plug-time fix: let Orchard do the replug

Orchard already has a virtual replug: it toggles the xHCI port `disable`
control (`replug.rs`, the rule 70 write permission). Defaults: wait 10 s after
the drop, port off 0.5 s, wait 5 s, up to 3 times. With
`ORCHARD_PORT_RESET_SECONDS=1` the resets land at about +1 s, +6.5 s, and
+12 s after the drop - the same shape as the 0/1/6/7 s countdown, but
electrical, not human-timed.

Run mode for this: `PATCH_TIMING=auto` tells the watcher to keep hands off the
cable and let Orchard reset the port. This removes the 1-second human action
that most likely failed in the 20:10 attempt (the device only enumerated
15-20 s after PATCH).

What was different at 15:26:

- `orchard-disklog` was the **0.3.15 build** (SHA-256 `beb8d7a1…d939`).
  The 19:25 run used the 0.3.20 rebuild (`c4e2a4b1…c272`).
- The PATCH watcher had the old fixed-time replug guidance. The current
  watcher waits `PATCH_WAIT_SECONDS` (default 8 s), then asks for **two**
  replugs about 2 s apart, because gaster itself says “at least 2 times”.

Action taken: the boot route is back on the exact 0.3.20→0.3.15 binary that
booted at 15:26 (`~/.local/bin/orchard-disklog`, SHA-256 `beb8d7a1…d939`),
while the install route keeps orchard CLI 0.3.20. The 0.3.20 disklog build is
kept as `~/.local/bin/orchard-disklog-0.3.20.bin`. This isolates one variable:
disklog binary + new replug timing, on the same cable and port.

The repo directory was renamed `ipad-jb` → `peng-pad` during the run. The
running chain kept the old absolute path; its INT trap could not rewrite the
checkpoint, so the checkpoint was corrected by hand to
`20-boot failed / interrupted`. **Do not rename the directory while a run is
active.**

Next attempt: same cable, same port, cold DFU, same command. If PWND appears,
the 0.3.20 disklog is the regression; if not, the replug timing change is the
next suspect and the old watcher behaviour must be reconstructed from the
15:26 logs.

## Prepared host state

- **orchard CLI 0.3.20** (latest released build, SHA-256
  `4b9b8692…a329`). Old binary kept as `~/.local/bin/orchard-0.3.16.prev`.
- **`orchard-disklog` rebuilt from the same 0.3.20 source** (tag `v0.3.20`,
  commit `e19b006`). Patch: `patches/orchard-disklog-0.3.20.patch`; binary
  SHA-256 `c4e2a4b1…c272`; rollback copy
  `~/.local/bin/orchard-disklog-0.3.16.prev`. It restores `--log`, starts the
  run log in `launch --disk`, and uses the `/run/udev` rule path.
- **`--log` smoke test passed offline:** `launch --disk <v3 image> --list
  --log <file>` prints the boot entry and writes the run log.
- **Tests:** full chain `PASS=28 WARN=1 FAIL=0`; quick chain
  `PASS=27 WARN=2 FAIL=0`.

## After a host reboot (the rule in `/run` is gone)

```sh
sudo mkdir -p /run/udev/rules.d      # the dir is missing after a reboot
./scripts/orchard-stable.sh setup usb     # needs sudo, run it in tmux
./scripts/orchard-stable.sh doctor        # USB access + usbmuxd = ready
./pipeline/run.sh --status                # checkpoint and gates intact
```

If `setup usb` fails with `cannot create ... /run/udev/rules.d/...: No such
file or directory`, the directory does not exist yet; create it first (above).
The repo copy `scripts/orchard-rule.users` now matches the **0.3.15** rule
(the binary every route uses), so doctor accepts the rule either way.

## Replug timing, printed by the CLI (0.3.16 disklog build)

The boot route's `orchard-disklog` is now built from tools tag `v0.3.16`
with four changes: `--log`, the run log in `launch --disk`, the `/run` udev
path, and a replug schedule printed at every post-exploit drop:

```
replug timing: at 'Unplug and replug the device now' -> [0s] unplug, [1s] plug back in
replug timing: [6s] unplug again, [7s] plug back in, [10s] done; then let the device return
replug timing: after PWND or an iBSS/m1n1 upload starts, stay connected; USB drops are normal
replug timing: no PWND after the reset window; stop, power off 10-15 s, enter a cold DFU, then retry
```

This is the schedule the successful runs followed (04:18 and 13:11 reached
`05ac:1014`; 15:26 booted). The state-driven "wait 8 s, then replug once"
variant did not reach PWND in any attempt today. The watcher now prints the
countdown itself, triggered by the tool's `Unplug and replug the device now`
line, and stops with a cold-DFU instruction if the device is still absent
after `[10s]`.

The pipeline watcher prints the same schedule and rings the terminal bell at
each step. The operator should hold the cable when `PATCH REACHED` appears;
the countdown starts only at the tool's `Unplug and replug the device now`
line:

| Step | Action | Why |
| --- | --- | --- |
| before | hold the cable, do not unplug | pulling on `Stage: PATCH` alone restarted gaster in the 16:32 attempt |
| `[0s]` | unplug | first cycle |
| `[1s]` | plug back in | close the first cycle |
| `[6s]` | unplug again | second cycle, this is the one that produced PWND at 15:26 |
| `[7s]` | plug back in | leave it connected |
| `[10s]` | hands off, wait for PWND | gaster has up to 120 s |

`PATCH_TIMING` overrides the offsets (default `0 1 6 7`) and
`PATCH_START_DELAY` adds a pre-roll if needed. If the device is still absent
after the countdown, the watcher waits `PATCH_POST_WAIT` (150 s) for
gaster/Orchard's own retry and only fails on the tool's failure lines.

### 20:02 and 20:05 — abort window experiment

`ORCHARD_GASTER_ABORT_MAX=2` (20:02) and `=1` (20:05) both made `SETUP` send
data (`0 to 2048 bytes went out`), but the iPad then dropped off USB before
`SPRAY` could start (`Waiting for the USB handle` with no device), and a port
reset did not bring it back. The source comment explains it: a non-zero abort
wait lets transfers go out whole and the device leaves DFU within seconds.
`ORCHARD_GASTER_ABORT_MAX` must stay at the default `0`.

With `0`, `SETUP` sometimes wins with 0 bytes (no pwn) and sometimes with
576-1728 bytes (the three runs that booted). The difference is a host-side USB
timing race, not cable/port. The iPad has been in DFU for hours across many
attempts; charging it from a wall charger before the next attempt is the next
cheap variable to remove.

The boot route now runs the **verified disklog binary** again
(`beb8d7a1…d939`, the one that booted at 15:26); the timing build is kept as
`orchard-disklog-timing-0.3.16.bin` so the countdown comes from the watcher
only. The 19:59 attempt followed the countdown but gaster won `SETUP` with
`0 bytes went out` — the runs that booted had 576–1728 bytes out. That is the
next suspect: `ORCHARD_GASTER_ABORT_MAX` (default 0) controls gaster's abort
window; set it to `1` or `2` to let transfers complete before the abort and
watch for a non-zero byte count. Stage 20 prints the engine's last 15
lines when it fails, so the exploit state and the CLI timing appear in the
operator's terminal.

## Hardware attempt

Preconditions: host rebooted (or at least no USB errors pending), one
`05ac:1227` present, node writable, no `1281`/`1014`, battery charged, no lock
or process, `doctor` ready.

Ask the operator to power off completely and enter DFU from off:

1. Hold Power 10–15 s.
2. Hold Power 3 s, keep holding and press Home for 10 s.
3. Release Power, keep Home for 5 s.
4. Screen stays black.

Then start the boot chain once:

```sh
./pipeline/run.sh --from 10-dfu
```

Run it in tmux because stage 10 needs sudo. At `PATCH`, act only on the
`▶ ACTION` line:

| ACTION says | Do |
| --- | --- |
| `PATCH reached` / `device self-recovered` / `back in DFU` | nothing, keep the cable |
| `device is absent after 1 s` | unplug and replug **once** |
| `pwned DFU reached` / `iBSS upload started` | nothing, drops are expected |
| failure / recovery prompt | Ctrl-C, **never Enter**, power off, cold DFU |

Success evidence: `PWND:[gaster]`, `Now you can boot untrusted images`,
`iBSS`/`m1n1` upload, `05ac:1014`, then SSH in `30-guest-verify`.

If `PWND` is not reached: stop, keep the logs, and change exactly one
variable — cable first, battery/charge second.

## Install Omarchy (after a successful boot, explicit approval required)

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install --from 70-install
```

The chain asks for a typed `ERASE`. It runs the installer once and does not
retry. Success: `INSTALL_OK=1`, then `80-boot-installed` sees `05ac:1014` and
SSH, then `90-verify` checks root `/dev/asp0n1p2`, `ID=omarchy`, and systemd.

## Arch image comparison (after the boot chain works)

- Image: `/mnt/vault/dev/hardware-lab/build/arch-distro/out/ipad-work-arch-disk-v3.img`
  (32,000,000,000 bytes; SHA-256 `1b50ea84…1f06`; root partition
  `root-v3.ext4`, SHA-256 `d68452d4…4003`).
- Boot route: stage `20-boot` with `MODE=disk`, profile `baseline`.
- Known gap: the Arch image's own initramfs may still have the unbounded NBD
  timeout (`patches/orchard-nbd-timeout.patch` is prepared but not built into
  this image). Verify before a long hardware run.

## Evidence to preserve

- Stage logs: `logs/pipeline/20261206-152540/`.
- Installer: `logs/install-pty-*.log`, `70-install-console-*.log`,
  `70-install-pty-*.log`.
- Kernel: `journalctl -k` around the attempt, including `PWND` lines.
- Never truncate or delete a log from an attempt before the next run finishes.

## Do not

- Do not run stage scripts or `scripts/ibss-install-pty.sh` by hand.
- Do not press Enter at an Orchard recovery prompt.
- Do not retry without power-cycling into a cold DFU.
- Do not write BootROM, iBSS, iBEC, m1n1, or Apple firmware.
- Do not commit `secrets/`, images, logs, or `state/`.
