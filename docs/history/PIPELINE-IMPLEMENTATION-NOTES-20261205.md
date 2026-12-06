# Pipeline Option A — implementation notes

Date: 2026-12-06. Contract: [PIPELINE-OPTION-A-BRIEF.md](PIPELINE-OPTION-A-BRIEF.md).
Operator guide: [pipeline/README.md](../../pipeline/README.md).

## 1. Final stage map

`pipeline/stages.tsv` is the single manifest, 5 tab-separated columns:
`workflow`, `name`, `script`, `responsibility`, `debug`.

| Workflow | Stage | Script | Responsibility |
|---|---|---|---|
| boot | `00-preflight` | `pipeline/stages/00-preflight.sh` | read-only host/kit/image checks; no USB write |
| boot | `10-dfu` | `pipeline/stages/10-dfu.sh` | rule 70 + usbmuxd, exactly one `05ac:1227` |
| boot | `20-boot` | `pipeline/stages/20-boot.sh` | one guarded, detached `scripts/boot-ipad.sh`; wait `05ac:1014` |
| boot | `30-guest-verify` | `pipeline/stages/30-guest-verify.sh` | NCM `172.16.42.2/30`, SSH, root NBD in disk mode, baseline, `BOOT_OK` |
| install | `40-wipe` | `pipeline/stages/40-wipe.sh` | dry-run + typed `ERASE`, only `/dev/asp0n1`, `WIPE_OK` |
| install | `50-poweroff` | `pipeline/stages/50-poweroff.sh` | guest poweroff, stop engine, `1014` gone, `POWEROFF_OK` |
| install | `60-dfu` | `pipeline/stages/60-dfu.sh` | second DFU, exactly one `1227`, `DFU2_OK` |
| install | `70-install` | `pipeline/stages/70-install.sh` | secrets/Orchard/lock checks, typed `ERASE`, installer once, `INSTALL_OK` |
| install | `80-boot-installed` | `pipeline/stages/80-boot-installed.sh` | reuse booted Linux or DFU → reference launch; wait SSH, `INSTALLED_BOOT_OK` |
| install | `90-verify` | `pipeline/stages/90-verify.sh` | root `/dev/asp0n1p2`, `ID=omarchy`, no failed units, `VERIFY_OK` |

The boot engine is `pipeline/engine/boot-engine.sh`. `scripts/boot-ipad.sh` is
only a guard: it requires `PIPELINE_ENGINE_CALL=1`, `PIPELINE_LOCK_HELD=1` and
`PIPELINE_STAGE_NAME=20-boot`, then execs the engine. Direct invocation exits 2.

## 2. State, lock and gates

- Lock: `state/pipeline.lock`, held on fd 9 by `pipeline/run.sh` for the whole
  workflow. `--list`/`--status` never take it and work while it is held.
- Checkpoint: `state/pipeline-state.env` for both workflows. There is no second
  install state. `state/pipeline-host.env` records reversible host changes;
  `state/pipeline-history.log` is append-only.
- Gates persist in the checkpoint: `BOOT_OK`, `WIPE_OK`, `POWEROFF_OK`,
  `DFU2_OK`, `INSTALL_OK`, `INSTALLED_BOOT_OK`, `VERIFY_OK`.
  `ALLOW_INTERNAL` is read from the environment on every destructive stage and
  is never persisted.
- Values are written by `state_encode` and read by `state_decode`; legacy
  `printf %q` values are accepted through `state_unquote`. No `source`/`eval`.
- Stage scripts require `PIPELINE_LOCK_HELD=1`; they are not operator entry
  points. `40-wipe`/`70-install` additionally require `ALLOW_INTERNAL=1` and
  `confirm_erase`, which needs a real TTY and ignores `PIPELINE_ASSUME_YES`.
- Install requires an existing `BOOT_OK=1` and `MODE=disk` from the boot
  checkpoint. `install --new-run` is refused.
- `scripts/install/` and `pipeline/install/` do not exist. There is no second
  install chain.

## 3. Trials, successes and limitations

Offline checks run on the host and on throwaway copies under `/tmp/opencode`.
Hardware trials used the real iPad only through `pipeline/run.sh`; **no wipe,
install or NAND write has been performed**.

### 3.1 Hardware trial log (2026-12-06, +07)

| Time | Run | Outcome | What happened and what changed |
|---|---|---|---|
| 03:52 | boot | FAIL | Detached engine lost the terminal; `sudo password needed but stdin is not a terminal` after DFU. The engine now asks stage 20 to apply the USB profile while stage 20 still owns the TTY. |
| 03:58 | boot | FAIL | gaster reached PATCH, but the operator never saw the replug prompt; no replug happened. Added a live PATCH watcher and guided unplug/replug sequence. |
| 04:04 | boot | FAIL | The iPad left DFU during SPRAY and returned as normal iOS (`05ac:12ab`). Added fail-fast for normal iOS; the same check also caught `1281` (see 12:59). |
| 04:18-04:26 | `20261206-035034` | **PASS** | First hardware boot: pwned DFU -> iBSS/iBEC -> m1n1 -> `05ac:1014` -> NCM -> SSH -> `BOOT_OK=1`. Stage 20 needed a manual `tee` kill, and stage 30 had to be rerun with the longer 1800 s wait. |
| 12:56 | cleanup | PASS | Guest was powered off, the engine stopped, and `05ac:1014` disappeared; reversible host changes were restored. |
| 12:59 | `20261206-125837` | FAIL | The expected transient `05ac:1281` was treated as fatal. The engine was killed after iBSS/iBEC, just before m1n1, and the iPad was left in Recovery. Root cause was a pipeline regression, not Orchard or the image. |
| 13:11-13:13 | `20261206-131115` | **PASS** | Clean second hardware boot: stage 20 applied the profile via the handshake and exited by itself; the pipeline logged 1281 as transient and continued; `1014` appeared 5 s later; stage 30 SSH came up after 84 s; root `/dev/nbd0p2`; 0 failed units; `BOOT_OK=1`. |
| 13:14 | cleanup | PASS | Guest shut down and cleanup stopped the engine; no Apple USB remained; checkpoint kept `BOOT_OK=1`. |
| 13:15-13:16 | `20261206-131115` resume | INTERRUPTED | A `--from 10-dfu` resume waited for DFU, then the operator interrupted it after ~55 s. No process or USB remained, but the checkpoint was left `10-dfu status=running`. The interrupt trap now marks the current stage `failed/ interrupted` instead of leaving a stale `running`. |
| 13:20 | install prep | PASS (offline) | `scripts/preflight-install.sh --allow-no-device --skip-ipsw-hash`: **27 PASS, 2 WARN, 0 FAIL**; rollback IPSW size and `idevicerestore` present; secrets valid; no installer/Orchard running. No wipe or install was started. |
| 13:25 | install preflight | PASS (offline) | Full IPSW SHA-256 run: `scripts/preflight-install.sh --allow-no-device`: **28 PASS, 1 WARN, 0 FAIL**. The only warning is no iPad connected. Rollback image hash matches; secrets valid; no installer/Orchard running. No wipe or install was started. |
| 15:28-15:31 | `20261206-152540` | **PASS** | Third hardware boot: SSH after 72 s, root `/dev/nbd0p2`, 0 failed units, `BOOT_OK=1`. Stage 30 was rerun at 15:31 to verify the clearer baseline: system/user failed-unit checks are now labelled, and a one-line summary prints before `BOOT_OK`. |
| 15:34 | `20261206-152540` | **PASS** (wipe) | `40-wipe` ran the guest dry-run, required the typed `ERASE`, and wiped only `/dev/asp0n1`. The guest then confirmed no partitions remain; `WIPE_OK=1`. iPadOS is no longer bootable. |
| 15:37 | `20261206-152540` | FAIL (operator step) | `50-poweroff` stopped the engine, but `05ac:1014` was still present because the iPad had not been powered off; the 60 s wait expired and the stage failed. No pipeline process remains. Retry after holding Power 10-15 s and confirming no `05ac` device. |
| 16:10-16:11 | `20261206-152540` | **PASS** | After the iPad was powered off, `50-poweroff` passed and set `POWEROFF_OK=1`. `60-dfu` found exactly one `05ac:1227`, verified the writable node `/dev/bus/usb/001/017`, and set `DFU2_OK=1`. The install chain is ready for `70-install`; no NAND install has been written yet. |
| 16:13-16:15 | `20261206-152540` | FAIL (install attempt) | `70-install` started the installer and reached gaster PATCH, but the Orchard TUI spinner hid the "Unplug and replug" line. No replug happened; Orchard reset the port three times, gave up, and the iPad became `05ac:1281` Recovery. The stage was stopped and marked `failed/interrupted`. Stage 70 now tails the installer run log and prints PATCH/replug as `ACTION`; no completed install was written. |
| 16:17-16:19 | `20261206-152540` | FAIL (install attempt) | Retried after a cold DFU. The pipeline printed ACTION PATCH/replug lines, but the Orchard TUI spinner overlapped them on the same terminal lines; USB stayed absent for ~56 s, Orchard gave up again, and the iPad returned to `05ac:1281`. Stopped and marked `failed/interrupted`. Stage 70 now redirects the installer TUI to `logs/pipeline/.../70-install-console-*.log`, so the terminal shows only ACTION/INFO. |
| 16:25-16:28 | `20261206-152540` | FAIL (install attempt) | Third attempt with the TUI isolated: ACTION lines were clean, but no replug was observed on USB after either PATCH prompt; Orchard retried PATCH and gave up, leaving `05ac:1281`. Stopped and marked `failed/interrupted`. Stage 70 now applies the baseline USB profile itself and the installer skips its pkexec MFi cleanup, mirroring the proven boot order; this is the next single variable. |
| 16:32-16:35 | `20261206-152540` | FAIL (script timing) | Fourth attempt: at PATCH the device self-recovered and was present in DFU, but the fixed `[0s] unplug` interrupted the new gaster RESET/SETUP cycle. gaster lost the device during SETUP and Orchard fell back to `05ac:1281`. The operator followed the script correctly; the countdown itself was wrong. Stage 70 was changed to state-driven guidance, but the 16:52 attempt proved it was incomplete. |
| 16:52-16:52:59 | `20261206-152540` | FAIL (watcher state) | Fifth attempt: PATCH 16:52:47, pwned DFU and `Sending the patched iBSS` at 16:52:54. The watcher still had a sticky `patch_seen` flag and no pwned/iBSS state, so it printed `device is absent: UNPLUG ...` at 16:52:54, 16:52:56 and 16:52:58 during the upload. The cable was replugged during iBSS; the installer failed at 16:52:59 with `recovery send: hardware fault or protocol violation`. |
| 16:53-16:54:39 | `20261206-152540` | FAIL (auto-retry) | The old `ibss-install-pty.sh` PTY feeder sent CR every 5 s. After the 16:52 failure, that CR selected Orchard's `Press Enter to start` recovery action, so the installer started a second attempt and reached PATCH at 16:53:57. This violated the no-retry contract. The run was stopped at 16:54:39; checkpoint `70-install failed/interrupted`. The feeder has been removed and PATCH guidance is now a shared pwned/iBSS-aware state machine. |
| 17:03-17:05:22 | `20261206-152540` | FAIL (no replug) | Sixth attempt with the new state machine: PATCH at 17:03:34, exactly one `device is absent after 1 s` ACTION at 17:03:36 and no repeat. No replug happened; Orchard reset the port three times and gave up at 17:05:22. Installer exit 8; stage 70 failed; no auto-retry. This validates the one-prompt/no-auto-retry path, not a completed install. |
| 17:06:40 | `20261206-152540` | FIX | The stage 70 watcher left an inner `tail \| while` subshell orphaned with fd 9 on `state/pipeline.lock` after the stage exited. Stopped it; lock free. Watchers now close fd 9, use process substitution and are killed with `pipeline_kill_tree`; stage 80 uses the same pattern. |

### 3.2 Offline suite

- `./tests/test_pipeline.sh`: **144 passed, 0 failed**. The suite covers:
  syntax, 10-stage manifest/layout, `--list` under a held lock, no state/log
  creation by read-only commands, hostile state values, resume `ok`/`failed`,
  unknown checkpoint, stage failure propagation (rc and `STATUS=failed`),
  install `BOOT_OK`/`MODE=disk`/`ALLOW_INTERNAL` gates, `ERASE` vs `--yes`,
  stage 70 refusing without DFU, debug scripts read-only under a held lock,
  USB-only NCM detection, wrapper/stage guards and legacy launcher guards.
- Actual `run.sh --from 20-boot` without a device: rc=1, checkpoint
  `20-boot status=failed`; no launcher started.
- `--from`/`--until` unknown stage: rc=2.
- State injection (`NOTE=exit 1; touch ...`): no marker file, value printed
  literally.
- `debug/*` checked against an mtime snapshot of `state/` and `logs/`: no
  changes. Debug scripts also ran while another process held the lock.
- Syntax: `bash -n` over pipeline, lib, debug, scripts and tests.
- Reference check: every `pipeline|debug|lib|scripts/*.sh` path named in
  pipeline/lib/debug exists.
- `ncm_wait` waits for the USB NCM interface after `05ac:1014` instead of
  treating a slow `cdc_ncm` bind as an SSH failure.
- Stage `20-boot` and the engine use a profile handshake. The engine runs
  preflight first, writes a request file, and waits; stage 20 applies the USB
  profile while it still has the operator's terminal for sudo, then writes the
  acknowledgement and the engine launches immediately. This keeps the proven
  "profile -> launch" timing and avoids the 03:52 failure
  (`sudo password needed but stdin is not a terminal`).
- Earlier, the profile was applied before the engine started and the engine
  skipped its own profile step. That opened a several-second window for udev to
  reload `apple_mfi_fastcharge`, and baseline runs had **no live PATCH watcher
  and no streamed engine output**, so PATCH/replug happened only in the log.
  The 03:58, 04:04 and 04:09 attempts show this: Orchard logged PATCH, but the
  operator never saw the prompt and could not replug. Stage 20 now follows the
  engine output on the operator's `/dev/tty` (the earlier background `tee` kept
  `run_stage`'s pipe open), and the engine always starts the lightweight
  `stage_watcher` (tail of the Orchard run log) for baseline as well as
  minimal. It prints PATCH, the guided replug sequence, and the normal-iOS
  failure. Stage 20 also pauses for Enter after applying the profile.
- A profile-order unit test covers baseline (`autoprobe=1`, MFI unload) and
  minimal (`autoprobe=0`, block, unbind).
- Stage 80 has offline coverage for re-applying the USB profile, showing
  PATCH/replug, never calling `scripts/boot-ipad.sh`, and treating transient
  1281 as informational. `debug/install.sh` is run read-only under a held lock
  and reports the next safe install action.
- Log-convention tests cover `ACTION` prompts, `wait_product_absent`, stage
  50's 300 s power-off wait, and stage 30's labelled system/user failed-unit
  output plus summary.
- Install preflight is now part of the operational chain: `40-wipe` calls it
  with `--allow-orchard-disk`, and `70-install` calls it again before ERASE.
  `tests/run-all.sh` is the single automated non-hardware chain (syntax +
  offline suite + preflight).
- The 2026-12-06 03:58 hardware retry used the new stage-20 profile path and
  reached gaster `PATCH` with `ret: true`, but the device left DFU during the
  following `SETUP`. The Orchard log asked for the manual replug; no replug
  happened before the automatic second attempt. Kernel log shows
  `apple_mfi_fastcharge` re-registering and `usbfs ... did not claim interface 0`
  before each disconnect. Stage 20 no longer says "do not unplug"; the engine
  now warns at `PATCH` and on `Unplug and replug`. Next hardware variable:
  cold power-off, DFU entered **from off** (not from recovery), and an immediate
  unplug/replug (at least twice) at `PATCH`.
- The 2026-12-06 04:04 retry failed even earlier: gaster reached `RESET` and
  `SETUP` but the iPad left DFU during `SPRAY` and returned as normal iOS
  (`05ac:12ab`). Kernel log again shows `apple_mfi_fastcharge` re-registering
  and USB resets. The run was stopped manually after the iPad was clearly in
  normal mode. `wait_single_product` fails fast if `12ab`/`12a8` appears while
  waiting for `1014`, and stage 20 stops its failed engine so it cannot wait
  15 minutes in the background.
- The 2026-12-06 04:18 hardware run with the handshake reached **05ac:1014
  Orchard Linux**: pwned DFU, iBSS/iBEC, device tree/trust cache/m1n1, and
  Orchard reported `The system has its disk`. Stage 20 completed OK.
- **The boot workflow then completed on hardware**: stage 30 set `BOOT_OK=1` at
  04:26:38 after SSH came up. Verified from the host:
  - `Linux peng-pad 7.3.0-rc1-orchard-apple-4k ... aarch64`
  - root: `/dev/nbd0p2` on `/`, ext4 (host-backed, not internal storage)
  - `systemctl --failed`: 0 loaded units
  - USB: `05ac:1014 Orchard Linux`, `bConfigurationValue=1`, `cdc_ncm` bound
  - NCM: `enp101s0f3u1` UP with `172.16.42.2/30`
  - checkpoint: `30-guest-verify status=ok`, gate `BOOT_OK=1`
  - the boot engine/Orchard remain alive serving the disk by design
- The 2026-12-06 12:59 retry exposed a regression in that fail-fast: the same
  check also treated **`05ac:1281` Recovery as fatal**. Orchard had already
  pwned DFU, sent iBSS/iBEC, and was about to send m1n1; the host saw 1281 for
  a moment and stage 20 killed the engine. The iPad was left in Recovery. This
  was not an Orchard or image failure: the successful 04:18 boot also passed
  through 1281. `wait_single_product` now only logs
  `Recovery 05ac:1281 seen; normal during iBSS/iBEC/m1n1, continuing` once and
  keeps waiting for 1014. Only normal iOS (`12ab`/`12a8`) remains fail-fast.
  Offline suite: **144 passed, 0 failed**.
- **Second clean hardware boot confirmed the final fixes** on 2026-12-06
  13:11-13:13 +07, run `20261206-131115` with the verified v3 image:
  - stage 20 applied the profile through the handshake and exited by itself;
    no `tee` process had to be killed;
  - the Orchard log showed the expected transient 1281 and the pipeline printed
    `Recovery 05ac:1281 seen; normal during iBSS/iBEC/m1n1, continuing`, then
    `1014` appeared 5 s later;
  - stage 30 found NCM, SSH came up after 84 s, root was `/dev/nbd0p2`, and
    `systemctl --failed` listed 0 units;
  - checkpoint `30-guest-verify status=ok`, `BOOT_OK=1`;
  - engine/Orchard remain alive serving the disk by design.
  No wipe or internal install was performed.
- The stage 30 wait was extended to 1800 s because the known v3 NBD/guest boot
  can take close to 1000 s. No wipe, install, or NAND write was performed;
  `asp0n1` still showed the APFS iPadOS partitions.

The test suite is the reproducible command:

```sh
./tests/test_pipeline.sh
```

## 4. Successes and limitations

### 4.1 Confirmed successes

- The boot workflow `00-preflight -> 30-guest-verify` completed **three times**
  on the real iPad; the 13:11 and 15:28 runs were clean and needed no manual
  intervention inside the pipeline.
- Stage 20 now exits by itself after the engine hands off the gadget; the old
  background-`tee` pipe leak is gone.
- `05ac:1281` Recovery is handled as a transient state. The successful 13:11
  run proves the fix on hardware: 1281 was logged, the engine stayed alive, and
  `1014` appeared 5 s later.
- Stage 30 verifies NCM, SSH, and the host-backed root before setting
  `BOOT_OK=1`; the 15:28 run had root `/dev/nbd0p2` and 0 failed units.
- Stage 30's tail is now unambiguous: the baseline labels system vs user failed
  units and prints `baseline summary: root=..., systemd failed units=...`
  immediately before `BOOT_OK=1`. The 15:31 hardware rerun produced exactly
  that sequence.
- Operator-facing logs now use `ACTION` for physical steps and commands, and
  `INFO` only for context. This applies to every pipeline/debug script that
  sources `lib/notify.sh`; stage 50 uses the shared `wait_product_absent`
  helper with a 300 s limit and 15 s progress lines.
- The log style now follows the Orchard visual language: a rule per section,
  per-level icons (`➜ ACTION`, `• STEP`, `ℹ INFO`, `✓ OK`, `! WARN`,
  `✗ FAIL`), and colour when stdout is a terminal. `run.sh` propagates the
  colour choice through `tee`; `NOTIFY_COLOR=never`/`NO_COLOR=1` gives plain
  logs. Stage 70 isolates the Orchard TUI in `70-install-console-*.log`, so the
  operator terminal shows only pipeline ACTION/INFO and PATCH guidance.
- Install preflight is currently green with the full IPSW hash: 28 PASS / 1 informational WARN (no device).
  Rollback IPSW size, secrets, Orchard doctor and `idevicerestore` are present.
- The read-only debug set now includes `./debug/install.sh`, which reports
  gates, secrets, installer lock, rollback readiness and the next safe command.
- Offline regression suite: **144 passed, 0 failed**, including stage 80
  PATCH/replug, profile re-application, no-wrapper, transient-1281 and
  read-only-debug checks.

### 4.2 Limitations and what is still unproven

- **Install `40-wipe`, `50-poweroff` and `60-dfu` have passed on hardware.**
  Six `70-install` attempts reached PATCH but none completed. The fourth (16:32)
  was a countdown bug: the device self-recovered, then the forced `[0s] unplug`
  interrupted gaster's RESET/SETUP and sent it to Recovery. The fifth (16:52)
  was a watcher-state bug: prompts continued after pwned DFU/iBSS, so the cable
  was replugged during the upload and the installer failed. That failure was
  then auto-retried because the PTY feeder sent Enter into Orchard's recovery
  prompt. The sixth attempt (17:03) exercised the new one-prompt/no-auto-retry
  watcher on hardware: it printed one absent ACTION, did not repeat it, and the
  installer exited 8 without retrying when no replug came. The watcher is now a
  shared state machine, the feeder is gone, and stage 70 still applies the
  baseline USB profile and skips the installer's pkexec cleanup. The 17:06
  orphan-watcher lock leak was also fixed by closing fd 9, using process
  substitution and killing the watcher tree. These changes are offline-tested;
  the next hardware attempt must confirm a full install. The old
  `ibss-install-pty.sh` route did install Omarchy A successfully on 2026-12-04;
  the new gated `70-install` -> `90-verify` chain has not completed on hardware
  yet.
- **Stage 80 is still the least-proven stage.** It now re-applies the USB
  profile and shows PATCH/replug prompts before the reference launch, but no
  post-install hardware log exists yet. The post-install USB state (DFU,
  already-booted Linux, or recovery) is intentionally not guessed; the stage
  prints **“đưa iPad về DFU rồi tiếp tục”** when it is unknown.
- **DFU/checkm8 remains manual and timing-sensitive.** Cold power-off, a direct
  cable, host USB state, and immediate replug at PATCH still matter. Software
  can show the prompt and fail fast; it cannot make the USB race deterministic.
- **Wipe is irreversible.** Only `/dev/asp0n1` is touched, but the iPadOS GPT is
  destroyed. Rollback depends on Apple still signing iPadOS 12.5.8/16H88 and on
  the IPSW remaining intact; check signing again immediately before wiping.
- **Battery/charger is not enforced by the pipeline.** The operator must confirm
  adequate charge and stable power before the 10-20 minute install. A power loss
  during NAND writes can corrupt the new root.
- The 13:15 interrupted resume left `state/pipeline-state.env` at
  `10-dfu status=running`; the 15:28 boot overwrote it. The interrupt trap now
  records `failed/ interrupted` instead of leaving a stale `running`. Use
  `--new-run` for a deliberately clean boot, especially before install.
- **`asp0n1` has been wiped** (`WIPE_OK=1`, 15:34): it has no partitions and
  iPadOS is no longer bootable. No internal install has been written yet;
  rollback is now the IPSW + `idevicerestore` path from DFU/Recovery.

### 4.3 Process/timing audit — 2026-12-06 17:08

The 16:52 hardware run exposed two timing bugs, and the 17:03 run exposed a
process-cleanup bug. All three are fixed before the next attempt:

- **PATCH guidance went stale after pwned/iBSS.** The watcher kept a sticky
  `patch_seen=1` and did not track pwned DFU or iBSS. The 16:52 log reached
  PATCH at 16:52:47, pwned at 16:52:54 and `Sending the patched iBSS` at
  16:52:54, but the terminal still printed
  `device is absent: UNPLUG ...` at 16:52:54, 16:52:56 and 16:52:58. The cable
  was replugged during the upload; the installer failed at 16:52:59 with
  `recovery send: hardware fault or protocol violation`.
- **The PTY feeder auto-answered recovery.** `ibss-install-pty.sh` sent a CR
  every 5 s. After the failure, that CR selected Orchard's
  `Press Enter to start` recovery action, so the installer started a second
  attempt and reached PATCH again at 16:53:57. This violated the no-retry
  contract. The feeder has been removed.
- **The watcher could outlive stage 70 and keep the lock.** The 17:03 run
  proved the one-prompt path works: PATCH at 17:03:34, one absent ACTION at
  17:03:36, no repeat, installer exit 8 at 17:05:22 and no auto-retry. But the
  inner `tail | while` subshell survived the stage, inherited fd 9 and sat in
  `anon_pipe_read` holding `state/pipeline.lock`. It was stopped at 17:06:40.
  Stage 70/80 watchers now close fd 9, use process substitution, and the stage
  trap kills the watcher tree with `pipeline_kill_tree`.

Fixes now in the tree, partially exercised on hardware at 17:03 but **not yet followed by a completed install**:

- `lib/patch.sh` is the single PATCH state machine for stage 70, the boot engine
  and stage 80. It tracks `PATCH_SEEN`, `PATCH_PWNED`, `PATCH_IBSS`,
  `PATCH_REPLUG_PROMPTED` and `PATCH_FAILED`.
- A missing device can produce **one** replug ACTION per PATCH, and only before
  pwned/iBSS. The check waits 1 s, then asks sysfs for 1227/1281 before touching
  the cable. After pwned/iBSS, or after a failure, USB drops are reported but
  never prompt.
- `scripts/ibss-install-pty.sh` no longer feeds Enter/CR into the PTY. Orchard
  may still show the recovery prompt, but it cannot auto-restart. The operator
  must press Ctrl-C and recover from a cold DFU instead of answering it.
- `run_stage` runs the stage as a background pipeline with `<&0` and waits for
  it, so a trapped INT/TERM interrupts the wait and the trap kills the stage
  tree. This was verified in a throwaway workspace
  (`/tmp/opencode/signal-test`): the stage child disappeared and
  `state/pipeline-state.env` recorded `failed/interrupted`.
- The watcher cleanup in stage 70 and stage 80 closes fd 9 and uses process
  substitution; `pipeline_kill_tree` kills the watcher and its tail. This
  directly addresses the 17:06 orphan. The fd-close/process-substitution
  pattern was also exercised against a temporary lock: `flock -n` succeeded
  while the watcher was alive, and TERM removed the watcher.

Also rechecked in this audit:

- Process detection matches actual Orchard/installer/idevicerestore/engine
  command lines and excludes ancestor processes. A
  `tail -f logs/ibss-install-pty.log` no longer blocks install or preflight.
- Install preflight runs automatically in `40-wipe` and `70-install`;
  `tests/run-all.sh` is the single automated non-hardware chain.

Verified on the host at 17:08: **144 tests pass**, `tests/run-all.sh --quick`
passes (`PASS=27 WARN=2 FAIL=0`), the full chain passes
(`PASS=28 WARN=1 FAIL=0`), the pipeline lock is free and no process remains.
The live iPad is not attached and not in DFU; the 16:52 and 17:03 logs are
preserved.

Remaining hardware risks: the one replug ACTION can still be missed (the 17:03
run missed it and Orchard gave up); `70-install` has not completed once;
`80-boot-installed` has no post-install log; the stage-40 preflight with a live
Orchard disk server has not been exercised on hardware; battery and iPadOS
signing must still be rechecked before `ERASE`. The verification sequence for
another agent is in `docs/AGENT-PROMPT-IPAD-BOOT.md` (“Verification handoff”).

## 5. `scripts/install/` status

Removed. All install stages run directly from `pipeline/run.sh install`.
`pipeline/install/` was never created. If an old note tells the operator to run
`scripts/install/run.sh`, that note is stale.

## 6. Suggested validation commands

```sh
bash -n pipeline/run.sh pipeline/lib.sh pipeline/stages/*.sh \
  pipeline/engine/*.sh lib/*.sh debug/*.sh scripts/*.sh tests/*.sh
./tests/test_pipeline.sh
./tests/run-all.sh --quick
./tests/run-all.sh

./pipeline/run.sh --list
./pipeline/run.sh --status
./pipeline/run.sh --from khong-ton-tai; echo "rc=$?"   # 2
./pipeline/run.sh --until khong-ton-tai; echo "rc=$?"  # 2

# Read-only while another process holds the lock:
flock state/pipeline.lock sleep 5 &
sleep 0.2
./pipeline/run.sh --list
./debug/state.sh
wait

# State injection on a COPY, never the live checkpoint:
# write NOTE=exit 1; touch /tmp/opencode/pwned, then run --status/debug/state.sh.
```

The host-only chain is the gate before hardware; it never touches the iPad.
For the hardware handoff sequence, use the “Verification handoff” section in
`docs/AGENT-PROMPT-IPAD-BOOT.md`.
