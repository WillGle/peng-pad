# Agent handoff — iPad Air 1 boot chain

Last updated: **2026-12-16**.

## Goal

Device name: **peng-pad**. The one hard rule: **DFU must stay reachable**. DFU is how Linux is installed or changed. iPadOS is gone and will not come back. There is no iPadOS fallback.

Get a reliable boot chain on the iPad Air 1 (`iPad4,1`, `j71`) with the official Orchard path, then:

1. Install **Omarchy A 0.4.10** to internal storage with the official `orchard install` flow.
2. Boot the **self-built Arch image** from the host with `launch --disk` and compare it with Omarchy.

The boot chain comes first. No distro work until DFU → exploit → iBSS → m1n1 → Linux → SSH works every time.

## Setup that worked — do not change it (2026-12-06 20:21)

The `mode=disk` boot passed on real hardware:

- PWND at 20:20:13 (`Now you can boot untrusted images`). iBSS, iBEC, and m1n1 sent.
- `05ac:1014` at 20:20:22. SSH up. Root on `/dev/nbd0p2`. `systemctl --failed` was 0. `BOOT_OK=1`. Stage `30-guest-verify ok`.
- Run `20261206-152540`. Evidence: `2-20-boot-201938.log`, `orchard-20261206-201939.log`, `3-30-guest-verify-202022.log`.

Keep this exact setup for the boot route:

1. `orchard-disklog` 0.3.15 build, SHA-256 `beb8d7a1c4f3f9d67d89fdbf46b8fd583627db41d5c4f82bcab89ae91e73d939`.
2. The install route uses the same binary. `ibss-install-pty.sh` sets `ORCHARD_PATCHED=$HOME/.local/bin/orchard-disklog` when it is not set. The 20:30 install failed with `orchard-patched` 0.3.20 (SETUP won in 1 try, no PWND). The 20:21 boot used 0.3.15.
3. `ORCHARD_GASTER_ABORT_MAX` unset (default 0).
4. Port reset stays at Orchard's default (10 s, up to 3 tries). The boot profile keeps the full `udevadm trigger --subsystem-match=usb` used by the 20:21 run; it is not narrowed to one vendor. No `PATCH_TIMING=auto`.
5. Manual countdown: `[0s]` unplug, `[1s]` plug, `[6s]` unplug, `[7s]` plug. Then hands off.
6. The run used USB path `1-2`. The port was not the cause.

`SETUP` showed 0 bytes and the exploit still worked. The byte count is not a pass signal. The second physical replug at `[6s]`/`[7s]` was the step that mattered. PWND came about 5.5 s after it.

Do not change the watcher timing, the disklog binary, or the abort and env settings for the boot route.

## What happened since (2026-12-07) — read before you retry

The gaster route kept reaching PATCH and then failing to reach PWND.

- The install route can use `ORCHARD_BOOT_ROUTE=checkra1n` instead (checkra1n → PongoOS → m1n1). A7 has no palera1n route.
- A cold DFU showed up as `05ac:1227` with an empty `bConfigurationValue` and no driver. checkra1n cannot open that state. It waits 120 s per try and never reaches the exploit. `./debug/dfu.sh` now flags this and asks for a power cycle.
- Selecting config 1 through usbfs made checkra1n start at once (checkm8 worked, `Booting PongoOS…`), but the download-mode device came back unconfigured too. Pongo upload was refused. The iPad came back as Recovery `1281`. Orchard reported `Pongo did not appear on USB`.
- `scripts/core/usb-dfu-configure.py` now sets config 1 on every `1227` while an installer runs. It stops on exit.
- checkra1n 0.1337.3 with its own Pongo was also tried. Same result: `Checkmate!`, then Recovery `1281` instead of Pongo `4141`. **The checkra1n route is closed.** checkm8 works on this A7. The Pongo handover does not.
- The 02:41 ibss try (cold DFU, set up, countdown followed) reached `SETUP won after 77 tries, 0 bytes`, `SPRAY`, `PATCH`. At the second unplug the iPad came back as Recovery `1281` and stayed there through three port resets. The port reset itself was fine. The BootROM had already started iBoot, so no PWND state was left.
- Host had been up since 19:15 (7+ hours, dozens of port resets). The next untried variable is a host reboot for fresh USB state.

## Script state after the 2026-12-18 attempts

Two attempts (02:09 and 02:19) reached gaster `PATCH` and then went to Recovery `1281`
without `PWND:[gaster]`; the logs are `logs/pipeline/20261218-020941/` and
`logs/pipeline/20261218-021949/`.

Script fixes after comparing with the 20:21 commit `665ad8b`:
- `lib/patch.sh`: countdown and post-PATCH watch run in a detached helper with
  absolute millisecond deadlines; the log reader no longer sleeps, so ACTION
  lines do not drift and PWND/failure lines are handled immediately.
- `pipeline/stages/20-boot.sh`: `Press Enter when ready` now comes **before**
  applying the USB profile; profile + launch happen back-to-back.
- `pipeline/lib.sh` and `pipeline/engine/boot-engine.sh`: restored the full
  `udevadm trigger --subsystem-match=usb` that the 20:21 run used.
- `pipeline/engine/boot-engine.sh`: cleanup kills the watcher process tree and
  replug helper; no orphan `boot-engine.sh`/`tail` remains.
- `pipeline/lib.sh`, `lib/usb.sh`: USB wait polling 0.2 s instead of 1 s.
- `scripts/core/preflight-ipad-boot.sh` and `lib/image.sh`: default image and
  manifest paths point inside this repo; SHA check accepts the pre-move path
  in `SHA256SUMS-v3`.

## Live state (check again before you touch anything)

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

Facts from 2026-12-16:

- No pipeline, installer, or Orchard process runs. Lock is FREE.
- Checkpoint: `20-boot` `failed` (`interrupted`, run `20261207-031711`). The old checkpoint still names the pre-rename image path `../build/...`, which no longer exists. The fixed default is now `build/` inside this repo. Start the next try with `--new-run --mode disk` so the image resolves to `build/arch-distro/out/ipad-work-arch-disk-v3.img`.
- Gates still set: `BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK`. Internal storage is wiped. There is no OS on the iPad.
- The iPad was last seen in Recovery `05ac:1281` after the 02:41 try. Power it off and enter a cold DFU before the next try.
- Host: NixOS, kernel 7.3.7, `drivers_autoprobe=1`, `usbmuxd` stopped by the pipeline (cleanup restores it).

## Where it used to stop

Every try reached gaster PATCH, then failed to reach `PWND:[gaster]`. After the exploit the iPad answers its device descriptor but times out on config reads (`-71`, `-110`, `-90`). Then the hub gives up.

Old tries (kept short; full notes are in `docs/history/`):

| Try | Port | Orchard | Result |
| --- | --- | --- | --- |
| 15:26 | `1-1` | 0.3.16 disklog | `PWND`, booted, SSH in 72 s |
| 16:52 | `1-1` | 0.3.16 disklog | `PWND`, iBSS sent, replugged mid-upload, failed |
| 17:03 | `1-2` | 0.3.16 disklog | no `PWND` |
| 17:22 | `1-2` | 0.3.16 patched | no `PWND` |
| 17:43 | `7-1` | 0.3.16 disklog | no `PWND`, slow descriptor timeouts |

Ruled out: USB port (three ports, two controllers), MFi driver (it did not bind in the 17:43 run), pipeline replug scripting (the watcher behaved). Left, in order: cable (the Apple USB-C to Lightning cable often fails to come back after checkm8), host USB state (reboot), battery level.

The 15:26 win had `SETUP won after 4651 tries` with up to 1728 bytes out. Later fails won after fewer tries with 0 bytes out. That gap is a note, not proof. The 20:21 win also had 0 bytes out and still passed.

## Host is ready

- **orchard CLI 0.3.20** (latest build, SHA-256 `4b9b8692…a329`). Old binary kept as `~/.local/bin/orchard-0.3.16.prev`.
- **`orchard-disklog` 0.3.15** for every route (SHA-256 `beb8d7a1…d939`). Patch: `patches/orchard-disklog-0.3.20.patch` is the 0.3.20 source patch; the 0.3.20 disklog build is kept as `~/.local/bin/orchard-disklog-0.3.20.bin` for comparison only. Rollback copy: `~/.local/bin/orchard-disklog-0.3.16.prev`.
- **`--log` smoke test passes.** `launch --disk <v3 image> --list --log <file>` prints the boot entry and writes the run log.
- **Tests pass.** Full chain `PASS=28 WARN=1 FAIL=0`. Quick chain `PASS=27 WARN=2 FAIL=0`.

## After a host reboot (the rule in `/run` is gone)

```sh
sudo mkdir -p /run/udev/rules.d      # the dir is missing after a reboot
./scripts/core/orchard-stable.sh setup usb     # needs sudo, run in tmux
./scripts/core/orchard-stable.sh doctor        # USB access + usbmuxd = ready
./pipeline/run.sh --status                # checkpoint and gates intact
```

The repo copy `scripts/core/orchard-rule.users` matches the **0.3.15** rule both routes use. Doctor accepts the rule either way.

## Replug timing (printed by the CLI)

The boot `orchard-disklog` is built from tools tag `v0.3.16` with four changes: `--log`, the run log in `launch --disk`, the `/run` udev path, and a replug plan printed at each post-exploit drop:

```
replug timing: at 'Unplug and replug the device now' -> [0s] unplug, [1s] plug back in
replug timing: [6s] unplug again, [7s] plug back in, [10s] done; then let the device return
replug timing: after PWND or an iBSS/m1n1 upload starts, stay connected; USB drops are normal
replug timing: no PWND after the reset window; stop, power off 10-15 s, enter a cold DFU, then retry
```

This is the plan the good runs followed. The watcher prints the same countdown. It starts only at the tool's `Unplug and replug the device now` line. It stops with a cold-DFU note if the device is still gone after `[10s]`.

Hold the cable when `PATCH REACHED` shows. Act only on the `▶ ACTION` line:

| Step | Action | Why |
| --- | --- | --- |
| before | hold the cable, do not unplug | pulling on `Stage: PATCH` alone restarted gaster once |
| `[0s]` | unplug | first cycle |
| `[1s]` | plug back in | close the first cycle |
| `[6s]` | unplug again | second cycle, the one that gave PWND at 15:26 and 20:21 |
| `[7s]` | plug back in | leave it connected |
| `[10s]` | hands off, wait for PWND | gaster has up to 120 s |

`PATCH_TIMING` shifts the offsets (default `0 1 6 7`). `PATCH_START_DELAY` adds lead time. If the device is still gone after the countdown, the watcher waits `PATCH_POST_WAIT` (150 s) for gaster or Orchard's own retry. It only fails on the tool's failure lines.

Note on the abort tries: `ORCHARD_GASTER_ABORT_MAX=2` and `=1` made `SETUP` send data (`0 to 2048 bytes went out`), but the iPad then left USB before `SPRAY` (`Waiting for the USB handle` with no device). The source comment says why: a non-zero abort wait lets transfers finish whole, and the device leaves DFU within seconds. Keep the default `0`.

## Hardware try

Needs: host rebooted (or at least no USB errors pending), one `05ac:1227` present, node writable, no `1281`/`1014`, battery charged, no lock, `doctor` ready.

Ask the operator to power off fully and enter DFU from off:

1. Hold Power 10–15 s.
2. Hold Power 3 s, keep it and press Home 10 s.
3. Release Power, keep Home 5 s.
4. Screen stays black.

Then run the boot chain once:

```sh
./pipeline/run.sh --new-run --mode disk
```

`--new-run` starts at `00-preflight` (read-only); do not add `--from 10-dfu` to a `--new-run` command. If the iPad is already in DFU, stage 10 detects it and continues without another prompt.

Run it in tmux. Stage 10 needs sudo. At PATCH, act only on the `▶ ACTION` line:

| ACTION says | Do |
| --- | --- |
| `PATCH reached` / `device self-recovered` / `back in DFU` | nothing, keep the cable |
| `device is absent after 1 s` | unplug and replug **once** |
| `pwned DFU reached` / `iBSS upload started` | nothing, drops are normal |
| failure / recovery prompt | Ctrl-C, **never Enter**, power off, cold DFU |

Good signs: `PWND:[gaster]`, `Now you can boot untrusted images`, iBSS and m1n1 upload, `05ac:1014`, then SSH in `30-guest-verify`.

If PWND does not come: stop, keep the logs, change exactly one thing. Cable first, battery and charge second.

## Install Omarchy (after a good boot, approval needed)

```sh
ALLOW_INTERNAL=1 \
ORCHARD_INDEX=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.10/index.toml \
  ./pipeline/run.sh install --from 70-install
```

The chain asks for a typed `ERASE`. It runs the installer once and does not retry. Success: `INSTALL_OK=1`, then `80-boot-installed` sees `05ac:1014` and SSH, then `90-verify` checks root `/dev/asp0n1p2`, `ID=omarchy`, and systemd.

## Arch image compare (after the boot chain works)

- Image: `build/arch-distro/out/ipad-work-arch-disk-v3.img` in this repo (32,000,000,000 bytes; SHA-256 `1b50ea84…1f06`; root partition `root-v3.ext4`, SHA-256 `d68452d4…4003`).
- Boot route: stage `20-boot` with `MODE=disk`, profile `baseline`.
- Known gap: the Arch image's own initramfs may still wait forever on NBD (`patches/orchard-nbd-timeout.patch` sets 30 s but is not built into this image). Check before a long hardware run.

## Keep this evidence

- Stage logs: `logs/pipeline/20261206-152540/`.
- Installer: `logs/install-pty-*.log`, `70-install-console-*.log`, `70-install-pty-*.log`.
- Kernel: `journalctl -k` around the try, including `PWND` lines.
- Never trim or delete a log from a try before the next run ends.

## Do not

- Do not run stage scripts or `scripts/core/ibss-install-pty.sh` by hand.
- Do not press Enter at an Orchard recovery prompt.
- Do not retry without a cold DFU.
- Do not write BootROM, iBSS, iBEC, m1n1, or Apple firmware.
- Do not commit `secrets/`, images, logs, or `state/`.
