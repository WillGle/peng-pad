# Agent handoff — iPad Air 1 boot chain

Last updated: **2026-12-18 04:41**.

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
4. Default manual `PATCH_TIMING="0 1 6 7"`: unplug at 0 s, plug back at 1 s; unplug at 6 s, plug back at 7 s. Plain replug, no Home-button action (Home+Power belongs to entering DFU). The post-PATCH window before Recovery is only ~3 s, so the countdown is anchored to gaster's `Unplug and replug the device now` line and runs in a detached helper. Follow the ACTION lines immediately.
5. Orchard's 10 s port-reset watcher stays **enabled** (upstream default) in both timings; `scripts/core/orchard-stable.sh` must not export `ORCHARD_PORT_RESET_SECONDS=0`. In the proven 20:21 orchard log the operator replugs never re-enumerated the device; PWND arrived via Orchard's port power-cycle at +12.3 s after PATCH. Run `20261218-042506` disabled it and the device stayed absent for the full 120 s limit. `PATCH_TIMING=auto` is opt-in: hands off the cable, let gaster reset USB and Orchard reset the port itself.
6. The boot profile keeps the full `udevadm trigger --subsystem-match=usb` used by the 20:21 run; it is not narrowed to one vendor.
7. The run used USB path `1-2`. The port was not the cause.

`SETUP` showed 0 bytes and the exploit still worked. The byte count is not a pass signal. Successful boots also show transient `unable to read config index 0 descriptor/start: -110` timeouts; `-19` (ENODEV) means a config read was aborted by a physical unplug.

Do not change the frozen setup (disklog binary SHA, abort env unset, profile, full udev trigger) or the default manual schedule. Keep `PATCH_TIMING=auto` only as an explicit experiment.

## What happened since (2026-12-07) — read before you retry

The gaster route kept reaching PATCH and then failing to reach PWND.

- The install route can use `ORCHARD_BOOT_ROUTE=checkra1n` instead (checkra1n → PongoOS → m1n1). A7 has no palera1n route.
- A cold DFU showed up as `05ac:1227` with an empty `bConfigurationValue` and no driver. checkra1n cannot open that state. It waits 120 s per try and never reaches the exploit. `./debug/dfu.sh` now flags this and asks for a power cycle.
- Selecting config 1 through usbfs made checkra1n start at once (checkm8 worked, `Booting PongoOS…`), but the download-mode device came back unconfigured too. Pongo upload was refused. The iPad came back as Recovery `1281`. Orchard reported `Pongo did not appear on USB`.
- `scripts/core/usb-dfu-configure.py` now sets config 1 on every `1227` while an installer runs. It stops on exit.
- checkra1n 0.1337.3 with its own Pongo was also tried. Same result: `Checkmate!`, then Recovery `1281` instead of Pongo `4141`. **The checkra1n route is closed.** checkm8 works on this A7. The Pongo handover does not.
- The 02:41 ibss try (cold DFU, manual countdown followed) reached `SETUP won after 77 tries, 0 bytes`, `SPRAY`, `PATCH`. The manual unplugs produced `descriptor/start: -19`; the iPad came back as Recovery `1281` and stayed there through three port resets. The port reset itself was fine. The BootROM had already started iBoot, so no PWND state was left.
- The 03:18 hands-off try (`20261218-031728`, new `PATCH_TIMING=auto` code) failed **before** `SPRAY`/`PATCH`. Gaster won `SETUP` after 904 attempts (`0 to 2048 bytes went out`), then only printed `[libusb] Waiting for the USB handle`. Orchard's port resets 1–3 arrived at 48.3/91.8/97.4 s after the drop, kernel showed repeated `unable to read config index 0 descriptor/start: -110`, and gaster hit its 120 s limit. There was no manual unplug, no `Stage: SPRAY`/`Stage: PATCH`, and no `PWND:[gaster]`. So that run was a pre-`SPRAY` SETUP/re-enumeration miss.
- The 03:46 hands-off try (`20261218-034556`) did reach PATCH: SETUP won after 75 attempts (`0 bytes out`), SPRAY at 03:46:06–12, `Stage: PATCH` at 03:46:12 (`PATCH_TIMING=auto`, hands off). After PATCH reset the device re-enumerated as plain `05ac:1227` (#101/#102), not `PWND:[gaster]`; kernel showed two config-read `-110` timeouts, `attempt power cycle`, then `device descriptor read/8: -110` for ~45 s. Orchard's port-reset 1 was logged only at 54.0 s after the drop (the sysfs write blocked while the kernel held enumeration); the device appeared as Recovery `05ac:1281`, Orchard tried resets 2–3, then gaster hit its 120 s limit at 03:48:07. Stage 20 failed at 03:48:09. There was no `-19` and no physical unplug. This is the same PATCH-miss signature as the failed 2026-12-06 attempts (19:25, 19:38, 20:10, 20:15) before the 20:21 success, not a script action error; the hands-off PATCH path has now been exercised and did not yield PWND on this try.
- The 03:57 hands-off retry (`20261218-035646`) repeated the same PATCH miss. SETUP won after only 7 attempts (`0 bytes`), PATCH at 03:57:19, then plain `1227` re-enumeration, `-110` config/descriptor timeouts, Orchard port-reset 1 blocked until 53.8 s after the drop, and gaster 120 s timeout at 03:59:14. Stage 20 failed at 03:59:16; the device disappeared from USB after the failed enumeration. No `-19`, no physical unplug, script followed the hands-off sequence.
- Host had been up since 19:15 (7+ hours, dozens of port resets). The next untried variable is a host reboot for fresh USB state.

## Script state after the 2026-12-18 attempts

Attempts `20261218-020941`, `021949`, `022537`, `024105` and `024522` all
reached gaster `PATCH` and then went to Recovery `1281` without `PWND:[gaster]`.
Every one has `unable to read config index 0 descriptor/start: -19` in
`journalctl -k` right after PATCH. Those runs used the old bare unplug/plug
prompt (no Home-hold instruction), ran Orchard's 10 s port-reset watcher
alongside the manual countdown, and had no CPU isolation for the watcher and
polling helpers. They did not test the documented Home-hold replug cleanly.

The later hands-off mode (`PATCH_TIMING=auto`) runs:

- `20261218-031728` has zero `-19` and failed after `SETUP` before `SPRAY`/`PATCH`
  with `Waiting for the USB handle` and repeated `-110` config-read timeouts.
- `20261218-034556` and `20261218-035646` reached PATCH with `PATCH_TIMING=auto`
  and still missed `PWND:[gaster]`: the device came back as plain `1227`,
  timed out on config reads (`-110`), blocked Orchard's port reset for ~54 s,
  and ended in Recovery `1281` or device loss. This matches the ordinary
  missed-PATCH pattern seen on 2026-12-06 before the 20:21 success.

Two hardware runs after the revert below (2026-12-18 04:32 on port `1-1`,
run `20261218-043234`, SETUP won after 45 attempts; 04:36 on port `1-2`,
run `20261218-043641`, SETUP won after 1114 attempts) reproduced the proven
Orchard sequence exactly — PATCH, replug countdown, Orchard port resets
1–3 fired, gave up — and missed PWND identically: the kernel loops
`device descriptor read -110/-90` for ~96 s after PATCH, Orchard's reset
write is blocked ~40 s (reset 1 logged 49.5/49.9 s after the drop vs 11.9 s
in the proven run), then the BootROM falls to Recovery `1281`. Ruled out by
these runs: USB port (`1-1` and `1-2` fail identically), SETUP attempt
count (1114 ≈ the proven 1120), MFI driver binding and `-110` retries
(both present in the proven win, where PWND enumerated at +11 s). The two
remaining confounded variables are the host kernel (7.3.9 now; both Dec 6
wins ran **7.3.7** per `journalctl --list-boots`, boots −5/−6 — an older
preflight comment claiming 7.3.6 wins was wrong and has been corrected)
and host uptime/state (wins were 15 and 66 min after a reboot; Dec 18
attempts ran 9.5–12 h after the Dec 17 16:37 reboot). Next single test:
reboot the host on 7.3.9 and retry within ~30 min; if the identical
`-110` loop recurs, boot gen37 (7.3.8, oldest retained — no 7.3.7
generation is retained any more).

The code has been fixed before the next hardware try (offline suite passes;
the two runs above are the hardware evidence since the revert):

- Default is the proven manual countdown `PATCH_TIMING="0 1 6 7"` again;
  `PATCH_TIMING=auto` is explicit opt-in only.
- Correction (2026-12-18, after run `20261218-042506`): the Home-hold replug
  text and the manual-mode `ORCHARD_PORT_RESET_SECONDS=0` export added in
  `84c8a25` were mistaken. The 04:25 run followed them exactly (countdown
  fired 0/1/6/7 s, operator replugged with Home held) and still missed PWND:
  the orchard log has zero port-reset lines, the kernel stalled on `-110`/
  `-90` enumeration after the replugs, and gaster hit its 120 s limit. Both
  inventions are reverted: plain replug text (as proven) and Orchard's
  port-reset watcher back at its upstream default in both timings.
- Orchard state lines no longer prompt a physical replug before gaster's
  `Unplug and replug` line, and are suppressed during the active countdown.
- Watchers, tails, the countdown helper, the USB-config helper and stage
  polling loops are pinned to housekeeping CPU 0 (`lib/cpu.sh`), leaving core
  15 free for gaster under `--busy-cpu`.
- `tail -s 0.05` and `sleep 0.2` polling were restored to the proven 1 s rate;
  the countdown helper remains detached with absolute deadlines.
- `pipeline/stages/20-boot.sh`: `Press Enter when ready` comes **before**
  applying the USB profile; profile + launch happen back-to-back.
- `pipeline/engine/boot-engine.sh`: cleanup kills the watcher process tree and
  replug helper.
- `pipeline/stages/20-boot.sh` tty tail now runs with `9>&-` (closing the
  pipeline lock fd, as stage 80 already did) plus a kill-children trap: the
  tail previously survived every failed stage, kept holding the lock, and
  blocked the next run (seen three times on 2026-12-18; had to be killed by
  hand). If `./pipeline/run.sh --status` says `lock: HELD` with no pipeline
  process running, check `ls -l /proc/[0-9]*/fd/* | grep pipeline.lock` for
  a stray `tail -F ...20-boot-engine.out`.
- `pipeline/lib.sh`, `lib/usb.sh`: USB wait polling is 1 s again, matching the
  proven run.
- `scripts/core/preflight-ipad-boot.sh` and `lib/image.sh`: default image and
  manifest paths point inside this repo; SHA check accepts the pre-move path
  in `SHA256SUMS-v3`.
- DFU prompts use Orchard's Home button steps: hold Home+Power together
  ~10 s, let go of Power, keep holding Home ~10 s, let go when `05ac:1227`
  appears.

The existing logs from 2026-12-18 before these fixes are kept unchanged.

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

Facts from 2026-12-18 04:41:

- No pipeline, installer, Orchard, or boot-engine process runs. Lock is FREE (three orphan stage-20 tty tails from the failed runs below were killed by hand; the fd-9 leak is fixed in code).
- Checkpoint: `20-boot` `failed` (run `20261218-043641`, port `1-2`). Gates: none. Image resolves to `build/arch-distro/out/ipad-work-arch-disk-v3.img`. Start the next try with `--new-run --mode disk` after a cold DFU.
- USB now shows the iPad in Recovery `05ac:1281` on `1-2` (leftover from the last failed attempt) — power it off 10–15 s and enter a cold DFU before any retry.
- Latest exploit attempts: `20261218-043234` (04:32, port `1-1`) and `20261218-043641` (04:36, port `1-2`), both failed at 20-boot after reproducing the proven sequence but stalling in post-PATCH kernel enumeration (`-110` loop → Recovery). See the post-revert runs note above.
- Host: NixOS, kernel 7.3.9 (gen38), `drivers_autoprobe=1`, `usbmuxd` stopped by the pipeline (cleanup restores it). Host has been up since 2026-12-17 16:37 (~12 h at last attempt); both successful boots ran kernel 7.3.7, 15–66 min after a reboot.
- `scripts/core/orchard-stable.sh` must NOT export `ORCHARD_PORT_RESET_SECONDS=0`. The upstream 10 s port-reset watcher stays enabled in manual mode; it delivered PWND in the proven run. (An earlier 2026-12-18 note here said the opposite; that was wrong — see the correction above and run `20261218-042506`.)

## Where it used to stop

Most earlier tries reached gaster PATCH, then failed to reach `PWND:[gaster]`. After the exploit the iPad answers its device descriptor but times out on config reads (`-71`, `-110`, `-90`). Then the hub gives up. The 03:18 hands-off run is the exception: it never reached `SPRAY`/`PATCH` and failed at the same re-enumeration step right after `SETUP`.

Old tries (kept short; full notes are in `docs/history/`):

| Try | Port | Orchard | Result |
| --- | --- | --- | --- |
| 15:26 | `1-1` | 0.3.16 disklog | `PWND`, booted, SSH in 72 s |
| 16:52 | `1-1` | 0.3.16 disklog | `PWND`, iBSS sent, replugged mid-upload, failed |
| 17:03 | `1-2` | 0.3.16 disklog | no `PWND` |
| 17:22 | `1-2` | 0.3.16 patched | no `PWND` |
| 17:43 | `7-1` | 0.3.16 disklog | no `PWND`, slow descriptor timeouts |

Ruled out: USB port (three ports, two controllers), MFi driver (it did not bind in the 17:43 run), and the cable/battery (the same hardware reached PWND and booted at 20:21). The remaining variable under test is the script/sequence timing and host USB state; the 2026-12-18 fixes remove the missing Home-hold instruction, the manual/port-reset collision, extra CPU preemption on gaster's core, and 20 Hz polling.

The 15:26 win had `SETUP won after 4651 tries` with up to 1728 bytes out. Later fails won after fewer tries with 0 bytes out. That gap is a note, not proof. The 20:21 win also had 0 bytes out and still passed.

## Host is ready

- **orchard CLI 0.3.20** (latest build, SHA-256 `4b9b8692…a329`). Old binary kept as `~/.local/bin/orchard-0.3.16.prev`.
- **`orchard-disklog` 0.3.15** for every route (SHA-256 `beb8d7a1…d939`). Patch: `patches/orchard-disklog-0.3.20.patch` is the 0.3.20 source patch; the 0.3.20 disklog build is kept as `~/.local/bin/orchard-disklog-0.3.20.bin` for comparison only. Rollback copy: `~/.local/bin/orchard-disklog-0.3.16.prev`.
- **`--log` smoke test passes.** `launch --disk <v3 image> --list --log <file>` prints the boot entry and writes the run log.
- **Tests pass.** Offline suite `177/177`; `./tests/run-all.sh --quick` passed (install preflight `PASS=28 WARN=1 FAIL=0`); `./tests/check_static.sh` passed `30/30`. Full IPSW hash was not rerun.

## After a host reboot (the rule in `/run` is gone)

```sh
sudo mkdir -p /run/udev/rules.d      # the dir is missing after a reboot
./scripts/core/orchard-stable.sh setup usb     # needs sudo, run in tmux
./scripts/core/orchard-stable.sh doctor        # USB access + usbmuxd = ready
./pipeline/run.sh --status                # checkpoint and gates intact
```

The repo copy `scripts/core/orchard-rule.users` matches the **0.3.15** rule both routes use. Doctor accepts the rule either way.

## PATCH and replug

The default is the manual 0/1/6/7 s countdown with Home held on both plug-ins:

| Log line | Script behavior |
| --- | --- |
| `Stage: PATCH` | STEP + INFO: hold the cable; countdown `[0s]` unplug, `[1s]` plug back, `[6s]` unplug, `[7s]` plug back |
| `Unplug and replug the device now` | starts the detached countdown helper |
| plug ACTION lines | `PLUG BACK NOW` (both cycles, plain replug; no Home action) |
| `[10s] DONE` | stay connected; helper watches USB for PWND/iBSS |
| `Now you can boot untrusted images.` | OK: pwned DFU reached |
| `USB port reset ...` | Orchard's watcher is enabled (upstream default) in both timings; hands off the cable while it power-cycles the port |
| `gave up` / `tool time limit is up` | FAIL + cold-DFU ACTION |

Orchard state lines are suppressed during the active countdown and do not prompt
a replug before gaster's `Unplug and replug` line. The helper runs in the
background, pinned to housekeeping CPU 0, and stops on PWND, iBSS, failure or
cleanup.

`PATCH_TIMING=auto` is explicit opt-in hands-off mode:

| Orchard log line | Script behavior |
| --- | --- |
| `Stage: PATCH` | STEP; INFO: keep hands off the cable |
| `Unplug and replug the device now` | INFO: Orchard resets the device itself, do NOT unplug |
| `USB now: no Apple device` | one INFO: keep hands off; Orchard resets the port after ~10 s |
| `USB port reset: the device dropped ...` | INFO: 10 s wait before the port reset |
| `USB port reset 1/2/3` | INFO: Orchard is resetting the port; keep hands off |
| `Now you can boot untrusted images.` | OK: pwned DFU reached |
| `gave up` / `tool time limit is up` | FAIL + cold-DFU ACTION |

In auto mode no countdown helper starts; Orchard's state and port-reset lines
are relayed passively and keep hands off.

Note on the abort tries: `ORCHARD_GASTER_ABORT_MAX=2` and `=1` made `SETUP`
send data (`0 to 2048 bytes went out`), but the iPad then left USB before
`SPRAY` (`Waiting for the USB handle` with no device). The source comment says
why: a non-zero abort wait lets transfers finish whole, and the device leaves
DFU within seconds. Keep the default `0`. The default run `20261218-031728`
showed the same pre-`SPRAY` `Waiting for the USB handle` failure with abort
range `0 to 0 ms` and a SETUP range of `0 to 2048 bytes`; it is a SETUP race
miss, not a reason to change the frozen abort setting.

## Hardware try

Needs: host rebooted (or at least no USB errors pending), one `05ac:1227` present, node writable, no `1281`/`1014`, battery charged, no lock, `doctor` ready.

Ask the operator to power off fully and enter DFU from off with Orchard's Home
button steps:

1. Hold Power 10–15 s until the screen stays black.
2. Connect the USB data cable.
3. Hold Home and Power together ~10 s.
4. Let go of Power, keep holding Home ~10 s.
5. Let go when the host reports `05ac:1227` in DFU mode (`IBFL:1C`).

Then run the boot chain once:

```sh
./pipeline/run.sh --new-run --mode disk
```

`--new-run` starts at `00-preflight` (read-only); do not add `--from 10-dfu` to a `--new-run` command. If the iPad is already in DFU, stage 10 detects it and continues without another prompt.

Run it in tmux. Stage 10 needs sudo. The script defaults to manual PATCH timing:
hold the cable ready and follow each ACTION line (plain unplug/plug back; no
Home-button action during the replug). Do not unplug at `Stage: PATCH` before the
countdown starts, and never press Enter at a recovery prompt.

| Message | Do |
| --- | --- |
| `Stage: PATCH` / `manual replug countdown` | hold the cable; get ready for `[0s]` |
| `[0s] UNPLUG NOW` / `[6s] UNPLUG AGAIN NOW` | unplug now |
| `[1s] PLUG BACK NOW` / `[7s] PLUG BACK NOW` | plug back in |
| `[10s] DONE...` | keep hands off the cable; stay connected |
| `pwned DFU reached` / `Now you can boot untrusted images.` / iBSS | stay connected; drops are normal |
| `gaster/Orchard did not reach PWND` / recovery prompt | Ctrl-C, **never Enter**, power off, cold DFU |

For a controlled hands-off experiment only:
`PATCH_TIMING=auto ./pipeline/run.sh --new-run --mode disk` keeps hands off and
leaves Orchard's 10 s port reset enabled.

Good signs: `PWND:[gaster]`, `Now you can boot untrusted images`, iBSS and m1n1 upload, `05ac:1014`, then SSH in `30-guest-verify`.

If PWND does not come: stop, keep the logs, power off, cold DFU. Change only one
explicit variable next time (for example try `PATCH_TIMING=auto` if manual
missed) and record it.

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
