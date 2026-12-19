#!/usr/bin/env bash
# Offline regression tests for the Option A pipeline.
#
# Every test runs against a throwaway copy of pipeline/, lib/, debug/ and
# scripts/ under /tmp/opencode. The real state/, logs/, USB devices and iPad are
# not touched. Hardware stages are replaced with stubs where needed.
#
#   ./tests/test_pipeline.sh
#   KEEP=1 ./tests/test_pipeline.sh   # keep temporary workspaces
#
# Exit code: 0 when every test passes, 1 otherwise.
set -uo pipefail

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
TEST_TMP=${TEST_TMP:-$(mktemp -d /tmp/opencode/pipeline-tests.XXXXXX)}
KEEP=${KEEP:-0}
# The real preflight needs the 2.8 GB IPSW, the release index and the network.
# Unit tests cover its wiring statically; keep this suite fully offline.
export PIPELINE_SKIP_INSTALL_PREFLIGHT=1
PASS=0
FAIL=0
HOLD_FD=""

cleanup() {
  release_lock
  if [ "$KEEP" = 1 ]; then
    printf '# kept: %s\n' "$TEST_TMP"
  else
    rm -rf "$TEST_TMP"
  fi
}
trap cleanup EXIT

ok() { PASS=$((PASS + 1)); printf 'ok %d - %s\n' "$((PASS + FAIL))" "$1"; }
not_ok() {
  FAIL=$((FAIL + 1))
  printf 'not ok %d - %s\n' "$((PASS + FAIL))" "$1"
  [ $# -gt 1 ] && [ -n "$2" ] && printf '%s\n' "$2" | sed 's/^/#   /'
}
assert_rc() { local n=$1 w=$2 g=${3:-$LAST_RC}; [ "$w" = "$g" ] && ok "$n" || not_ok "$n" "want rc=$w got rc=$g"$'\n'"$LAST_OUT"; }
assert_eq() { local n=$1 w=$2 g=$3; [ "$w" = "$g" ] && ok "$n" || not_ok "$n" "want [$w] got [$g]"; }
assert_contains() { [[ "${3:-$LAST_OUT}" == *"$2"* ]] && ok "$1" || not_ok "$1" "missing [$2] in [${3:-$LAST_OUT}]"; }
assert_no_file() { [ ! -e "$2" ] && ok "$1" || not_ok "$1" "unexpected $2"; }

LAST_OUT=""
LAST_RC=0
run_cmd() { LAST_OUT=$("$@" 2>&1); LAST_RC=$?; }

new_ws() {
  local d
  d=$(mktemp -d "$TEST_TMP/ws.XXXXXX") || return 1
  mkdir -p "$d/state" "$d/logs" "$d/build/arch-distro/out" || return 1
  cp -a "$ROOT/pipeline" "$d/pipeline" || return 1
  cp -a "$ROOT/lib" "$d/lib" || return 1
  cp -a "$ROOT/debug" "$d/debug" || return 1
  cp -a "$ROOT/scripts" "$d/scripts" || return 1
  : >"$d/build/arch-distro/out/ipad-work-arch-disk-v3.img"
  printf '%s\n' "$d"
}

run_pipeline() {
  local ws=$1
  shift
  run_cmd env -u MODE -u IMAGE -u PROFILE -u PIPELINE_ASSUME_YES \
    -u PIPELINE_LOCK_HELD -u PIPELINE_STAGE_NAME -u PIPELINE_ENGINE_CALL \
    -u PIPELINE_RUN_ID -u PIPELINE_LOG_DIR \
    LAB_BUILD="$ws/build" timeout 20 "$ws/pipeline/run.sh" "$@"
}

hold_lock() {
  local file=$1
  exec {HOLD_FD}>"$file" || return 1
  flock -n "$HOLD_FD" || return 1
}
release_lock() {
  [ -n "$HOLD_FD" ] || return 0
  flock -u "$HOLD_FD" 2>/dev/null || true
  exec {HOLD_FD}>&-
  HOLD_FD=""
}

stub_stage() {
  local ws=$1 name=$2 body=$3
  printf '#!/usr/bin/env bash\n%s\n' "$body" >"$ws/pipeline/stages/$name.sh"
  chmod +x "$ws/pipeline/stages/$name.sh"
}

write_state() {
  local ws=$1 stage=$2 index=$3 status=$4
  cat >"$ws/state/pipeline-state.env" <<EOF
RUN_ID=test-run
WORKFLOW=boot
MODE=reference
IMAGE=
PROFILE=baseline
STAGE=$stage
INDEX=$index
STATUS=$status
NOTE=test
LOG=
UPDATED=2026-12-06T00:00:00+07:00
EOF
}

command -v timeout >/dev/null 2>&1 || { echo 'timeout required' >&2; exit 1; }
command -v flock >/dev/null 2>&1 || { echo 'flock required' >&2; exit 1; }

# ---------------------------------------------------------------------------
# 1. Syntax, manifest and layout
# ---------------------------------------------------------------------------
syntax_errors=""
count=0
while IFS= read -r -d '' f; do
  count=$((count + 1))
  bash -n "$f" 2>/dev/null || syntax_errors+="$f"$'\n'
done < <(find "$ROOT/pipeline" "$ROOT/lib" "$ROOT/debug" "$ROOT/scripts" "$ROOT/tests" -name '*.sh' -print0)
[ -z "$syntax_errors" ] && ok "bash -n ($count files)" || not_ok "bash -n" "$syntax_errors"

manifest="$ROOT/pipeline/stages.tsv"
names=()
workflows=()
manifest_errors=""
while IFS=$'\t' read -r wf name script resp debug; do
  case "$wf" in ''|'#'*) continue ;; esac
  [ -n "$name" ] || manifest_errors+="empty name"$'\n'
  [ -n "$script" ] || manifest_errors+="missing script for $name"$'\n'
  [ -n "$resp" ] || manifest_errors+="missing responsibility for $name"$'\n'
  [ -n "$debug" ] || manifest_errors+="missing debug for $name"$'\n'
  [ -f "$ROOT/pipeline/stages/$script" ] || manifest_errors+="missing stage file $script"$'\n'
  [ -f "$ROOT/$debug" ] || manifest_errors+="missing debug file $debug"$'\n'
  [ -x "$ROOT/$debug" ] || manifest_errors+="debug not executable $debug"$'\n'
  names+=("$name")
  workflows+=("$wf")
done <"$manifest"
assert_eq "manifest has ten stages" 10 "${#names[@]}"
assert_eq "manifest order" \
  "00-preflight 10-dfu 20-boot 30-guest-verify 40-wipe 50-poweroff 60-dfu 70-install 80-boot-installed 90-verify" \
  "${names[*]}"
boot_count=0; install_count=0
for wf in "${workflows[@]}"; do
  case "$wf" in boot) boot_count=$((boot_count+1));; install) install_count=$((install_count+1));; *) manifest_errors+="bad workflow $wf"$'\n';; esac
done
assert_eq "four boot stages" 4 "$boot_count"
assert_eq "six install stages" 6 "$install_count"
[ -z "$manifest_errors" ] && ok "manifest references exist" || not_ok "manifest references" "$manifest_errors"
[ ! -e "$ROOT/debug/chain-state.sh" ] && ok "old debug/chain-state.sh removed" || not_ok "old debug/chain-state.sh removed"
[ ! -e "$ROOT/scripts/install" ] && ok "old scripts/install/ removed" || not_ok "old scripts/install/ removed"

# ---------------------------------------------------------------------------
# 2. Help, guard and argument validation
# ---------------------------------------------------------------------------
run_cmd timeout 10 "$ROOT/pipeline/run.sh" --help
assert_rc "pipeline --help exits 0" 0
assert_contains "--help documents install" "run.sh install"
run_cmd env -u PIPELINE_ENGINE_CALL -u PIPELINE_LOCK_HELD -u PIPELINE_STAGE_NAME "$ROOT/scripts/core/boot-ipad.sh"
assert_rc "boot-ipad.sh refuses direct use" 2

ws=$(new_ws) || exit 1
run_pipeline "$ws" --from khong-ton-tai
assert_rc "--from rejects unknown stage" 2
assert_contains "--from names the error" "unknown or ambiguous stage"
run_pipeline "$ws" --until khong-ton-tai
assert_rc "--until rejects unknown stage" 2
run_pipeline "$ws" --new-run --from 10-dfu
assert_rc "--new-run rejects later --from" 2
run_pipeline "$ws" --mode khong-ton-tai
assert_rc "unknown mode rejected" 2
run_pipeline "$ws" --new-run --mode disk --image "$ws/khong-co.img"
assert_rc "missing disk image rejected" 2
run_pipeline "$ws" install --new-run
assert_rc "install refuses --new-run" 2

# ---------------------------------------------------------------------------
# 3. State injection is inert (both on-disk formats)
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
marker="$ws/PWNED"
{
  printf 'RUN_ID=test\nWORKFLOW=boot\nMODE=reference\nIMAGE=\nPROFILE=baseline\n'
  printf 'STAGE=00-preflight\nINDEX=0\nSTATUS=failed\n'
  printf 'NOTE=exit 1; touch %s\n' "$marker"
  printf 'LOG=\nUPDATED=now\n'
} >"$ws/state/pipeline-state.env"
run_cmd timeout 10 "$ws/debug/state.sh"
assert_rc "debug/state reads hostile state" 0
assert_no_file "state note was not executed" "$marker"
run_pipeline "$ws" --status
assert_rc "--status reads hostile state" 0
assert_no_file "--status did not execute the note" "$marker"

encoded="'\$(touch $marker)'"
decoded=$(bash -c '. "$1/lib/state.sh"; state_unquote "$2"' _ "$ROOT" "$encoded")
assert_eq "state_unquote keeps command substitution literal" '$(touch '"$marker"')' "$decoded"
assert_no_file "state_unquote did not execute the value" "$marker"

# ---------------------------------------------------------------------------
# 4. --list / --status never take the lock
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
hold_lock "$ws/state/pipeline.lock" || exit 1
run_pipeline "$ws" --list
assert_rc "--list exits 0 while lock held" 0
assert_contains "--list reports HELD" "lock: HELD"
for stage in "${names[@]}"; do assert_contains "--list shows $stage" "$stage"; done
run_pipeline "$ws" install --list
assert_rc "install --list exits 0 while lock held" 0
assert_contains "install --list shows 70-install" "70-install"
assert_no_file "--list did not create checkpoint" "$ws/state/pipeline-state.env"
assert_no_file "--list did not create history" "$ws/state/pipeline-history.log"
assert_no_file "--list did not create stage logs" "$ws/logs/pipeline"
release_lock

# ---------------------------------------------------------------------------
# 5. Resume and failure propagation
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
for s in 10-dfu 20-boot 30-guest-verify; do stub_stage "$ws" "$s" "echo STUB-$s"; done
write_state "$ws" 00-preflight 0 ok
run_pipeline "$ws" --until 30-guest-verify
assert_rc "ok checkpoint resumes at next stage" 0
assert_contains "resume starts at 10-dfu" "STUB-10-dfu"
assert_contains "resume reaches 20-boot" "STUB-20-boot"
assert_contains "resume reaches 30-guest-verify" "STUB-30-guest-verify"

write_state "$ws" 10-dfu 1 failed
run_pipeline "$ws" --until 10-dfu
assert_rc "failed checkpoint retries same stage" 0
assert_contains "failed stage is rerun" "STUB-10-dfu"
assert_contains "resume reports failed status" "resume checkpoint: 10-dfu (status failed)"

write_state "$ws" gone 99 ok
run_pipeline "$ws" --until 30-guest-verify
assert_rc "unknown checkpoint stage is refused" 2
assert_contains "unknown checkpoint explains --from" "start explicitly with --from"

write_state "$ws" 10-dfu 1 ok
stub_stage "$ws" 20-boot 'echo STUB-20-FAIL; exit 7'
run_pipeline "$ws" --from 20-boot
assert_rc "stage failure propagates rc" 7
assert_contains "stage output is shown" "STUB-20-FAIL"
assert_contains "checkpoint is failed" "STATUS=failed" "$(cat "$ws/state/pipeline-state.env")"
log=$(find "$ws/logs/pipeline" -type f -name '*20-boot*.log' | head -1)
[ -n "$log" ] && assert_contains "failed stage log is kept" "STUB-20-FAIL" "$(cat "$log")" ||
  not_ok "failed stage log is kept" "no 20-boot log"

# ---------------------------------------------------------------------------
# 6. Install gates and typed ERASE
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
write_state "$ws" 30-guest-verify 3 ok
sed -i 's/^MODE=reference/MODE=disk/' "$ws/state/pipeline-state.env"
sed -i "s|^IMAGE=.*|IMAGE=$ws/build/arch-distro/out/ipad-work-arch-disk-v3.img|" "$ws/state/pipeline-state.env"
run_pipeline "$ws" install --from 40-wipe
assert_rc "install without BOOT_OK fails" 1
assert_contains "install names BOOT_OK" "requires BOOT_OK=1"

cat >"$ws/state/pipeline-state.env" <<EOF
RUN_ID=install-test
WORKFLOW=install
MODE=reference
IMAGE=
PROFILE=baseline
STAGE=30-guest-verify
INDEX=3
STATUS=ok
BOOT_OK=1
EOF
run_pipeline "$ws" install --from 40-wipe
assert_rc "install refuses reference mode" 2
assert_contains "install names disk mode" "requires MODE=disk"

cat >"$ws/state/pipeline-state.env" <<EOF
RUN_ID=install-test
WORKFLOW=install
MODE=disk
IMAGE=$ws/build/arch-distro/out/ipad-work-arch-disk-v3.img
PROFILE=baseline
STAGE=30-guest-verify
INDEX=3
STATUS=ok
BOOT_OK=1
EOF
run_cmd env -u ALLOW_INTERNAL LAB_BUILD="$ws/build" timeout 20 "$ws/pipeline/run.sh" install --from 40-wipe
assert_rc "wipe without ALLOW_INTERNAL fails" 1
assert_contains "wipe names ALLOW_INTERNAL" "ALLOW_INTERNAL=1 is required"
run_cmd env -u ALLOW_INTERNAL PIPELINE_ASSUME_YES=1 LAB_BUILD="$ws/build" timeout 20 \
  "$ws/pipeline/run.sh" install --from 40-wipe
assert_rc "--yes does not replace ALLOW_INTERNAL" 1
assert_contains "ALLOW_INTERNAL is still named" "ALLOW_INTERNAL=1 is required"
run_cmd env PIPELINE_ASSUME_YES=1 bash -c '. "$1/pipeline/lib.sh"; confirm_erase test' _ "$ws" </dev/null
assert_rc "confirm_erase ignores --yes without a TTY" 1
assert_contains "confirm_erase explains the ERASE rule" "PIPELINE_ASSUME_YES does not apply"

cat >"$ws/state/pipeline-state.env" <<EOF
RUN_ID=install-test
WORKFLOW=install
MODE=disk
IMAGE=$ws/build/arch-distro/out/ipad-work-arch-disk-v3.img
PROFILE=baseline
STAGE=70-install
INDEX=7
STATUS=ok
BOOT_OK=1
WIPE_OK=1
POWEROFF_OK=1
DFU2_OK=1
EOF
mkdir -p "$ws/secrets"
printf 'dummy\n' >"$ws/secrets/password.txt"
printf '123456\n' >"$ws/secrets/pin.txt"
run_cmd env ALLOW_INTERNAL=1 LAB_BUILD="$ws/build" timeout 20 "$ws/pipeline/run.sh" install --from 70-install
assert_rc "stage 70 stops before the installer" 1
# Without a device this names the missing 05ac:1227. If the lab iPad happens to
# be in DFU during an offline test, the stage must still stop at typed ERASE.
if [[ "$LAST_OUT" == *"expected exactly one 05ac:1227"* ||
      "$LAST_OUT" == *"typed ERASE confirmation"* ||
      "$LAST_OUT" == *"05ac:1014 is present"* ||
      "$LAST_OUT" == *"Orchard USB access is not ready"* ]]; then
  ok "stage 70 refuses to run the installer without an operator"
else
  not_ok "stage 70 refuses to run the installer without an operator" "$LAST_OUT"
fi
assert_no_file "stage 70 did not create the installer lock" "$ws/state/ibss-install-pty.lock"

# ---------------------------------------------------------------------------
# 7. Debug scripts are read-only under a held lock
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
hold_lock "$ws/state/pipeline.lock" || exit 1
before=$(find "$ws/state" "$ws/logs" -type f 2>/dev/null | sort)
for s in state install host udev usb dfu gadget net guest processes image logs preflight rollback; do
  run_cmd env LAB_BUILD="$ws/build" timeout 30 "$ws/debug/$s.sh"
  [ "$LAST_RC" -eq 124 ] && not_ok "debug/$s.sh did not wait for the lock" "timeout" ||
    ok "debug/$s.sh ran without the lock"
done
run_cmd env LAB_BUILD="$ws/build" timeout 20 "$ws/debug/state.sh"
assert_contains "debug/state reports HELD" "HELD"
run_cmd env LAB_BUILD="$ws/build" timeout 20 "$ws/debug/install.sh"
assert_rc "debug/install exits 0 before an install checkpoint" 0
assert_contains "debug/install names the boot prerequisite" "boot the host-backed guest first" "$LAST_OUT"
after=$(find "$ws/state" "$ws/logs" -type f 2>/dev/null | sort)
assert_eq "debug did not create or modify state/log files" "$before" "$after"
release_lock

# ---------------------------------------------------------------------------
# 8. NCM detection selects only USB-backed interfaces
# ---------------------------------------------------------------------------
fake="$TEST_TMP/sysfs-main"
mkdir -p "$fake/net/enp2s0" "$fake/net/usb0" \
  "$fake/devices/pci0000:00/0000:00:1f.6" "$fake/bus/pci/drivers/r8169" \
  "$fake/devices/usb1/1-2/1-2:1.0" "$fake/bus/usb/drivers/cdc_ncm"
ln -s "$fake/devices/pci0000:00/0000:00:1f.6" "$fake/net/enp2s0/device"
ln -s "$fake/bus/pci/drivers/r8169" "$fake/devices/pci0000:00/0000:00:1f.6/driver"
ln -s "$fake/devices/usb1/1-2/1-2:1.0" "$fake/net/usb0/device"
ln -s "$fake/bus/usb/drivers/cdc_ncm" "$fake/devices/usb1/1-2/1-2:1.0/driver"
run_cmd env NET_SYSFS="$fake/net" bash -c '. "$1/lib/net.sh"; net_iface_driver enp2s0' _ "$ROOT"
assert_eq "NCM helper reads the PCI driver" "r8169" "$LAST_OUT"
run_cmd env NET_SYSFS="$fake/net" bash -c '. "$1/lib/net.sh"; net_ncm_iface' _ "$ROOT"
assert_eq "NCM helper picks cdc_ncm USB interface" "usb0" "$LAST_OUT"
run_cmd env NET_SYSFS="$fake/net" NCM_WAIT_SECONDS=2 bash -c '. "$1/pipeline/lib.sh"; ncm_wait 2 test' _ "$ROOT"
assert_rc "ncm_wait finds the USB interface" 0
assert_eq "ncm_wait prints the USB interface" "usb0" "$LAST_OUT"

fake2="$TEST_TMP/sysfs-pci"
mkdir -p "$fake2/net/enp2s0" "$fake2/devices/pci0000:00/0000:00:1f.6" "$fake2/bus/pci/drivers/r8169"
ln -s "$fake2/devices/pci0000:00/0000:00:1f.6" "$fake2/net/enp2s0/device"
ln -s "$fake2/bus/pci/drivers/r8169" "$fake2/devices/pci0000:00/0000:00:1f.6/driver"
run_cmd env NET_SYSFS="$fake2/net" bash -c '. "$1/lib/net.sh"; net_ncm_iface' _ "$ROOT"
assert_rc "NCM helper rejects PCI-only host" 1
assert_eq "NCM helper prints nothing for PCI-only host" "" "$LAST_OUT"

# ---------------------------------------------------------------------------
# 9. Wrapper guard and direct stage guard
# ---------------------------------------------------------------------------
ws=$(new_ws) || exit 1
printf '#!/usr/bin/env bash\necho ENGINE-STUB\n' >"$ws/pipeline/engine/boot-engine.sh"
chmod +x "$ws/pipeline/engine/boot-engine.sh"
run_cmd env PIPELINE_ENGINE_CALL=1 PIPELINE_LOCK_HELD=1 PIPELINE_STAGE_NAME=20-boot \
  "$ws/scripts/core/boot-ipad.sh"
assert_rc "guarded wrapper runs the engine stub" 0
assert_contains "guarded wrapper reaches the engine" "ENGINE-STUB"
run_cmd env -u PIPELINE_LOCK_HELD PIPELINE_ENGINE_CALL=1 PIPELINE_STAGE_NAME=20-boot \
  "$ws/scripts/core/boot-ipad.sh"
assert_rc "wrapper refuses without lock proof" 2
run_cmd env -u PIPELINE_LOCK_HELD bash "$ws/pipeline/stages/00-preflight.sh"
assert_rc "stage script refuses direct execution" 2

# ---------------------------------------------------------------------------
# 10. USB profile handshake, engine watchers and wait_single_product
# ---------------------------------------------------------------------------
profile_out=$(bash -c '
  . "$1/pipeline/lib.sh"
  host_mfi_block_remove() { echo remove-block; }
  host_mfi_block_create() { echo create-block; }
  host_autoprobe_set() { echo "autoprobe=$1"; }
  host_mfi_unload() { echo unload-mfi; }
  host_mfi_unbind() { echo "unbind=$1"; }
  host_udev_reload() { echo udev-reload; }
  sleep() { :; }
  host_apply_profile baseline /fake/dfu
  host_apply_profile minimal /fake/dfu
' _ "$ROOT" 2>&1)
assert_contains "baseline profile removes the MFI block" "remove-block" "$profile_out"
assert_contains "baseline profile forces autoprobe=1" "autoprobe=1" "$profile_out"
assert_contains "baseline profile unloads MFI" "unload-mfi" "$profile_out"
assert_contains "minimal profile creates the MFI block" "create-block" "$profile_out"
assert_contains "minimal profile forces autoprobe=0" "autoprobe=0" "$profile_out"
assert_contains "minimal profile unbinds the DFU device" "unbind=/fake/dfu" "$profile_out"
grep -q 'host_apply_profile "$PROFILE" "$request_dir"' "$ROOT/pipeline/stages/20-boot.sh" &&
  ok "stage 20 applies the profile when the engine asks" ||
  not_ok "stage 20 applies the profile when the engine asks"
grep -q 'PIPELINE_PROFILE_DEFERRED=1' "$ROOT/pipeline/stages/20-boot.sh" &&
  grep -q 'PIPELINE_PROFILE_REQUEST=' "$ROOT/pipeline/stages/20-boot.sh" &&
  ok "stage 20 starts the engine with the profile handshake" ||
  not_ok "stage 20 starts the engine with the profile handshake"
grep -q 'PROFILE_DEFERRED' "$ROOT/pipeline/engine/boot-engine.sh" &&
  grep -q 'PROFILE_ACK' "$ROOT/pipeline/engine/boot-engine.sh" &&
  ok "the engine waits for the profile acknowledgement" ||
  not_ok "the engine waits for the profile acknowledgement"
grep -q 'stage_watcher' "$ROOT/pipeline/engine/boot-engine.sh" &&
  ok "the engine has a live PATCH/replug watcher" ||
  not_ok "the engine has a live PATCH/replug watcher"

grep -q 'patch_watch_line' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  grep -q 'đưa iPad về DFU rồi tiếp tục' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  ok "stage 80 uses the shared PATCH watcher and the unknown-state instruction" ||
  not_ok "stage 80 uses the shared PATCH watcher and the unknown-state instruction"
grep -q 'host_apply_profile' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  ok "stage 80 re-applies the USB profile before launching" ||
  not_ok "stage 80 re-applies the USB profile before launching"
if grep -v '^[[:space:]]*#' "$ROOT/pipeline/stages/80-boot-installed.sh" | grep -q 'scripts/core/boot-ipad.sh'; then
  not_ok "stage 80 never calls the boot wrapper"
else
  ok "stage 80 never calls the boot wrapper"
fi
grep -q 'Recovery 05ac:1281 is transient' "$ROOT/lib/patch.sh" &&
  grep -q 'do not replug while it is present' "$ROOT/lib/patch.sh" &&
  ok "the shared watcher treats 1281 as transient" ||
  not_ok "the shared watcher treats 1281 as transient"
grep -q 'Stage: PATCH' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'patch_watch_line "$SCOPE"' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'installer_watch_pid' "$ROOT/pipeline/stages/70-install.sh" &&
  ok "stage 70 feeds the shared PATCH watcher" ||
  not_ok "stage 70 feeds the shared PATCH watcher"
grep -q 'ASSUME_YES=1 PTYLOG="$ptylog" "$INSTALL_SCRIPT" >"$console" 2>&1'   "$ROOT/pipeline/stages/70-install.sh" &&
  ok "stage 70 isolates the installer TUI from pipeline logs" ||
  not_ok "stage 70 isolates the installer TUI from pipeline logs"
grep -q 'host_apply_profile "${PROFILE:-baseline}"' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'PIPELINE_PROFILE_PREPARED=1' "$ROOT/pipeline/stages/70-install.sh" &&
  ok "stage 70 applies the USB profile before the installer" ||
  not_ok "stage 70 applies the USB profile before the installer"
grep -q 'PIPELINE_PROFILE_PREPARED' "$ROOT/scripts/core/ibss-install-pty.sh" &&
  ok "the installer skips its own MFi cleanup when the profile is prepared" ||
  not_ok "the installer skips its own MFi cleanup when the profile is prepared"
grep -qi 'do not unplug' "$ROOT/lib/patch.sh" &&
  grep -q 'USB now: no Apple device' "$ROOT/lib/patch.sh" &&
  grep -q 'usb_has_product 1227' "$ROOT/lib/patch.sh" &&
  grep -q 'PATCH_PWNED' "$ROOT/lib/patch.sh" &&
  grep -q 'PATCH_IBSS' "$ROOT/lib/patch.sh" &&
  grep -q 'PATCH_REPLUG_PROMPTED' "$ROOT/lib/patch.sh" &&
  ok "the shared PATCH watcher is state-driven and debounced" ||
  not_ok "the shared PATCH watcher is state-driven and debounced"
grep -q 'patch_watch_line replug' "$ROOT/pipeline/engine/boot-engine.sh" &&
  grep -q 'patch_watch_line replug' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  ok "the boot engine and stage 80 use the shared PATCH watcher" ||
  not_ok "the boot engine and stage 80 use the shared PATCH watcher"
grep -q 'pipeline_kill_children' "$ROOT/pipeline/run.sh" &&
  grep -q 'pipeline_kill_children' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q '9>&-' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q '9>&-' "$ROOT/scripts/core/ibss-install-pty.sh" &&
  grep -q '"$@" <&0 2>&1 | tee -a "$log" &' "$ROOT/pipeline/lib.sh" &&
  grep -q 'wait "$child"' "$ROOT/pipeline/lib.sh" &&
  ok "interrupt cleanup kills stage children and closes inherited lock fds" ||
  not_ok "interrupt cleanup kills stage children and closes inherited lock fds"
grep -q 'done < <(tail -n +1 -F "$logfile" 2>/dev/null 9>&-)' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q ') 9>&- &' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'pipeline_kill_tree "$installer_watch_pid"' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'done < <(tail -n +1 -F "$launchlog" 2>/dev/null 9>&-)' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  grep -q ') 9>&- &' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  grep -q 'pipeline_kill_tree "$orchard_watch_pid"' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  ok "watchers drop the lock fd and cannot outlive their stage" ||
  not_ok "watchers drop the lock fd and cannot outlive their stage"
if grep -q "seq 1 180" "$ROOT/scripts/core/ibss-install-pty.sh" ||
   grep -q "printf '\\r'" "$ROOT/scripts/core/ibss-install-pty.sh"; then
  not_ok "the installer does not auto-press Enter into a recovery prompt"
else
  ok "the installer does not auto-press Enter into a recovery prompt"
fi
[ -x "$ROOT/tests/run-all.sh" ] && bash -n "$ROOT/tests/run-all.sh" &&
  ok "the automated test chain is executable" ||
  not_ok "the automated test chain is executable"
grep -q 'install_preflight "$SCOPE" running-guest' "$ROOT/pipeline/stages/40-wipe.sh" &&
  grep -q 'install_preflight "$SCOPE"' "$ROOT/pipeline/stages/70-install.sh" &&
  ok "wipe and install run the install preflight inside the chain" ||
  not_ok "wipe and install run the install preflight inside the chain"

# 05ac:1281 Recovery is a normal transient state between iBSS/iBEC and m1n1.
# It must only be reported, never treated as fatal. 12ab/12a8 (normal iOS) is
# still a fail-fast because it cannot become 1014 by itself.
run_cmd bash -c '
  . "$1/pipeline/lib.sh"
  state=recovery
  usb_product_dirs() {
    case "$state" in
      recovery) [ "$1" = 1281 ] && printf "/fake/1281\n" ;;
      linux) [ "$1" = 1014 ] && printf "/fake/1014\n" ;;
    esac
  }
  usb_has_product() {
    case "$state" in
      recovery) [ "$1" = 1281 ] ;;
      linux) [ "$1" = 1014 ] ;;
    esac
  }
  sleep() { state=linux; }
  wait_single_product 1014 5 test
' _ "$ROOT"
assert_rc "wait_single_product survives transient 1281" 0
assert_contains "wait_single_product reports transient 1281" "Recovery 05ac:1281 seen" "$LAST_OUT"
assert_contains "wait_single_product still reaches 1014 after 1281" "05ac:1014 present" "$LAST_OUT"
run_cmd bash -c '
  . "$1/pipeline/lib.sh"
  usb_product_dirs() { [ "$1" = 12ab ] && printf "/fake/12ab\n"; return 0; }
  usb_has_product() { [ "$1" = 12ab ]; }
  wait_single_product 1014 5 test
' _ "$ROOT"
assert_rc "wait_single_product fails fast on normal iOS" 1
assert_contains "wait_single_product explains normal iOS" "booted normal iOS" "$LAST_OUT"

# PATCH guidance must be driven by USB state and must go quiet after pwned/iBSS.
# Default is the manual 0/1/6/7 countdown; auto (Orchard port reset) is opt-in.
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  unset PATCH_TIMING
  patch_timing_is_auto && { echo "default-auto"; exit 1; }
  [ "$(patch_timing_value)" = "0 1 6 7" ] || { echo "value=$(patch_timing_value)"; exit 1; }
  PATCH_TIMING=auto
  patch_timing_is_auto || { echo "auto-not-auto"; exit 1; }
  echo selection-ok
' _ "$ROOT"
assert_rc "PATCH timing defaults to manual 0 1 6 7; auto is explicit" 0
assert_contains "PATCH timing selector reports ok" "selection-ok" "$LAST_OUT"
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  PATCH_TIMING=auto
  usb_has_product() { return 1; }
  PATCH_HELPER_PID_FILE=$2
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "Unplug and replug the device now"
  patch_watch_line test "USB now: no Apple device"
  [ ! -e "$PATCH_HELPER_PID_FILE" ] || { echo "helper-started"; exit 1; }
' _ "$ROOT" "$TEST_TMP/auto-replug.pid"
assert_rc "explicit auto PATCH timing is hands-off and starts no helper" 0
assert_contains "auto PATCH guidance says keep hands off" "keep hands off" "$LAST_OUT"
if printf '%s\n' "$LAST_OUT" | grep -qE 'UNPLUG NOW|HOLD Home|UNPLUG the cable'; then
  not_ok "auto PATCH guidance never asks to unplug" "$LAST_OUT"
else
  ok "auto PATCH guidance never asks to unplug"
fi
# Default manual mode waits for gaster's replug line; Orchard state lines do
# not trigger a physical action early.
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  unset PATCH_TIMING
  usb_has_product() { return 1; }
  PATCH_HELPER_PID_FILE=$2
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "USB now: no Apple device"
  patch_watch_line test "USB now: no Apple device"
  [ ! -e "$PATCH_HELPER_PID_FILE" ] || { echo "helper-started-early"; exit 1; }
' _ "$ROOT" "$TEST_TMP/default-absent.pid"
assert_rc "manual PATCH waits for the tool replug line before acting" 0
assert_contains "manual absent state reports waiting for the countdown" "waiting for gaster's replug line" "$LAST_OUT"
[ "$(printf '%s\n' "$LAST_OUT" | grep -c "waiting for gaster's replug line")" = 1 ] &&
  ok "manual absent state is reported once" ||
  not_ok "manual absent state repeats" "$LAST_OUT"
if printf '%s\n' "$LAST_OUT" | grep -q 'UNPLUG'; then
  not_ok "manual absent state does not prompt a replug before the countdown" "$LAST_OUT"
else
  ok "manual absent state does not prompt a replug before the countdown"
fi
# The detached helper itself asks for the proven plain replug steps.
run_cmd env PATCH_TIMING="0 1 2 3" PATCH_POST_WAIT=-10 bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  _patch_sleep_until_ms() { :; }
  usb_has_product() { return 1; }
  _patch_helper_main test
' _ "$ROOT"
assert_rc "manual countdown helper emits its four steps" 0
assert_contains "manual countdown first step unplugs" "UNPLUG NOW" "$LAST_OUT"
assert_contains "manual countdown plug step plugs back" "PLUG BACK NOW" "$LAST_OUT"
[ "$(printf '%s\n' "$LAST_OUT" | grep -c 'PLUG BACK NOW')" = 2 ] &&
  ok "manual countdown plugs back twice" ||
  not_ok "manual countdown plug-back steps" "$LAST_OUT"
if printf '%s\n' "$LAST_OUT" | grep -qi 'hold'; then
  not_ok "manual countdown has no invented Home-hold instruction" "$LAST_OUT"
else
  ok "manual countdown has no invented Home-hold instruction"
fi
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  usb_has_product() { return 1; }
  sleep() { :; }
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "Now you can boot untrusted images."
  patch_watch_line test "USB now: no Apple device"
  patch_watch_line test "USB now: no Apple device"
' _ "$ROOT"
assert_rc "patch watcher accepts pwned DFU" 0
if printf '%s\n' "$LAST_OUT" | grep -q 'UNPLUG'; then
  not_ok "patch watcher stays quiet after pwned DFU" "$LAST_OUT"
else
  ok "patch watcher stays quiet after pwned DFU"
fi
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  usb_has_product() { return 1; }
  sleep() { :; }
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "Sending the patched iBSS"
  patch_watch_line test "USB now: no Apple device"
  patch_watch_line test "USB now: Recovery"
' _ "$ROOT"
assert_rc "patch watcher accepts iBSS drops" 0
if printf '%s\n' "$LAST_OUT" | grep -q 'UNPLUG'; then
  not_ok "patch watcher stays quiet during iBSS" "$LAST_OUT"
else
  ok "patch watcher stays quiet during iBSS"
fi
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  usb_has_product() { return 0; }
  sleep() { :; }
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "USB now: no Apple device"
' _ "$ROOT"
assert_rc "manual PATCH watcher checks USB before prompting" 0
assert_contains "manual PATCH watcher sees a self-recovered device" "device returned by itself" "$LAST_OUT"
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  usb_has_product() { return 1; }
  sleep() { :; }
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "problem: failed: ChainFailed"
  patch_watch_line test "USB now: no Apple device"
' _ "$ROOT"
assert_rc "patch watcher accepts a failed attempt" 0
if printf '%s\n' "$LAST_OUT" | grep -q 'UNPLUG'; then
  not_ok "patch watcher stays quiet after a failed attempt" "$LAST_OUT"
else
  ok "patch watcher stays quiet after a failed attempt"
fi
# During an active manual countdown, Orchard state lines must not contradict it.
run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  usb_has_product() { return 1; }
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  PATCH_COUNTDOWN=1
  PATCH_COUNTDOWN_UNTIL_MS=$(( $(_patch_now_ms) + 5000 ))
  patch_watch_line test "USB port reset: not needed, the device came back by itself"
  patch_watch_line test "USB now: Dfu at 1-1"
  patch_watch_line test "USB now: Recovery at 1-1"
  patch_watch_line test "USB now: no Apple device"
' _ "$ROOT"
assert_rc "manual countdown suppresses stale state lines" 0
if printf '%s\n' "$LAST_OUT" | grep -qE 'self-recovered|back in DFU|Recovery 05ac:1281 is transient|still absent'; then
  not_ok "manual countdown state lines are suppressed" "$LAST_OUT"
else
  ok "manual countdown state lines are suppressed"
fi

run_cmd bash -c '
  . "$1/lib/notify.sh"
  . "$1/lib/patch.sh"
  unset PATCH_TIMING
  usb_has_product() { return 1; }
  PATCH_HELPER_PID_FILE=$2
  start=$(date +%s%3N)
  patch_watch_reset
  patch_watch_line test "Stage: PATCH"
  patch_watch_line test "Unplug and replug the device now"
  end=$(date +%s%3N)
  elapsed=$((end - start))
  [ "$elapsed" -lt 1000 ] || { echo "slow=$elapsed"; exit 1; }
  [ -s "$PATCH_HELPER_PID_FILE" ] || { echo "no-pid-file"; exit 1; }
  pid=$(cat "$PATCH_HELPER_PID_FILE")
  patch_stop_helper
  sleep 0.1
  if kill -0 "$pid" 2>/dev/null; then echo "helper-alive pid=$pid"; exit 1; fi
  echo "elapsed=$elapsed"
' _ "$ROOT" "$TEST_TMP/replug-helper-test.pid"
assert_rc "default manual PATCH countdown runs in the background and is cleaned up" 0
assert_contains "manual PATCH watcher returns without blocking on the countdown" "elapsed=" "$LAST_OUT"
# The Orchard wrapper leaves Orchard's own 10 s port-reset watcher at its
# upstream default in both timings (the proven boot needed it), and honors an
# explicit caller setting.
orchard_stub="$TEST_TMP/orchard-stable-stub"
mkdir -p "$orchard_stub"
cat >"$orchard_stub/orig" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat >"$orchard_stub/patched" <<'EOF'
#!/usr/bin/env bash
printf 'port_reset=%s timing=%s\n' "${ORCHARD_PORT_RESET_SECONDS-unset}" "${PATCH_TIMING-unset}"
EOF
chmod +x "$orchard_stub/orig" "$orchard_stub/patched"
touch -d '2 minutes ago' "$orchard_stub/orig"
touch "$orchard_stub/patched"
run_cmd env -u PATCH_TIMING -u ORCHARD_PORT_RESET_SECONDS \
  ORCHARD_ORIG="$orchard_stub/orig" ORCHARD_PATCHED="$orchard_stub/patched" \
  "$ROOT/scripts/core/orchard-stable.sh" launch --ibss
assert_rc "orchard-stable runs with the manual default" 0
assert_contains "orchard-stable leaves Orchard port reset at the upstream default in manual mode" "port_reset=unset" "$LAST_OUT"
run_cmd env -u ORCHARD_PORT_RESET_SECONDS PATCH_TIMING=auto \
  ORCHARD_ORIG="$orchard_stub/orig" ORCHARD_PATCHED="$orchard_stub/patched" \
  "$ROOT/scripts/core/orchard-stable.sh" launch --ibss
assert_rc "orchard-stable runs with auto timing" 0
assert_contains "orchard-stable leaves Orchard port reset unset in auto mode" "port_reset=unset" "$LAST_OUT"
run_cmd env -u PATCH_TIMING ORCHARD_PORT_RESET_SECONDS=3 \
  ORCHARD_ORIG="$orchard_stub/orig" ORCHARD_PATCHED="$orchard_stub/patched" \
  "$ROOT/scripts/core/orchard-stable.sh" launch --ibss
assert_contains "orchard-stable honors an explicit ORCHARD_PORT_RESET_SECONDS" "port_reset=3" "$LAST_OUT"
# Housekeeping CPU affinity: pinned watcher/helper processes stay off gaster's
# --busy-cpu core.
cpu_bin="$TEST_TMP/cpu-stub-bin"
mkdir -p "$cpu_bin"
cat >"$cpu_bin/getconf" <<'EOF'
#!/usr/bin/env bash
printf '16\n'
EOF
cat >"$cpu_bin/taskset" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$TASKSET_LOG"
if [ "$1" = "-c" ]; then
  shift 2
  exec "$@"
fi
exit 0
EOF
chmod +x "$cpu_bin/getconf" "$cpu_bin/taskset"
taskset_log="$TEST_TMP/taskset.log"
: >"$taskset_log"
run_cmd env PATH="$cpu_bin:$PATH" TASKSET_LOG="$taskset_log" bash -c '
  . "$1/lib/cpu.sh"
  cpu_pin_self
  cpu_housekeeping sh -c "echo housekeeping-ran"
' _ "$ROOT"
assert_rc "housekeeping CPU helpers run" 0
assert_contains "cpu_housekeeping runs the requested command" "housekeeping-ran" "$LAST_OUT"
grep -q '^-pc 0 ' "$taskset_log" && grep -q '^-c 0 ' "$taskset_log" &&
  ok "cpu helpers pin to housekeeping core 0" ||
  not_ok "cpu helpers did not pin to core 0" "$(cat "$taskset_log" 2>/dev/null)"
if grep -Rqs -- 'tail .* -s 0\.05' "$ROOT/pipeline" "$ROOT/lib" "$ROOT/scripts/core"; then
  not_ok "no 20 Hz tail polling remains"
else
  ok "no 20 Hz tail polling remains"
fi
if awk '/^usb_wait_product\(\)/,/^}/' "$ROOT/lib/usb.sh" | grep -q 'sleep 0\.'; then
  not_ok "usb_wait_product polls at the proven 1 s rate"
else
  ok "usb_wait_product polls at the proven 1 s rate"
fi
if awk '/^wait_single_product\(\)/,/^}/' "$ROOT/pipeline/lib.sh" | grep -q 'sleep 0\.'; then
  not_ok "wait_single_product polls at the proven 1 s rate"
else
  ok "wait_single_product polls at the proven 1 s rate"
fi
grep -q 'cpu_pin_self' "$ROOT/lib/patch.sh" &&
  grep -q 'cpu_pin_self' "$ROOT/pipeline/engine/boot-engine.sh" &&
  grep -q 'cpu_pin_self' "$ROOT/pipeline/stages/20-boot.sh" &&
  grep -q 'cpu_pin_self' "$ROOT/pipeline/stages/70-install.sh" &&
  grep -q 'cpu_pin_self' "$ROOT/pipeline/stages/80-boot-installed.sh" &&
  grep -q 'cpu_housekeeping tail' "$ROOT/pipeline/stages/20-boot.sh" &&
  ok "watchers, polling loops and the countdown helper use the housekeeping CPU" ||
  not_ok "housekeeping CPU isolation is incomplete"
if grep -q 'HOLD Home' "$ROOT/pipeline/engine/boot-engine.sh" "$ROOT/pipeline/stages/20-boot.sh" \
     "$ROOT/pipeline/stages/70-install.sh" "$ROOT/pipeline/stages/80-boot-installed.sh" \
     "$ROOT/lib/patch.sh"; then
  not_ok "operator prompts have no invented Home-hold replug"
else
  ok "operator prompts have no invented Home-hold replug"
fi
grep -q 'hold Home+Power together 10s' "$ROOT/pipeline/stages/60-dfu.sh" &&
  grep -q 'keep holding Home 10s' "$ROOT/pipeline/stages/60-dfu.sh" &&
  grep -q 'keep holding Home ~10 s' "$ROOT/scripts/core/ibss-install-pty.sh" &&
  ok "DFU prompts use Orchard's Home+Power sequence" ||
  not_ok "DFU prompts use Orchard's Home+Power sequence"
run_cmd bash -c '
  . "$1/lib/patch.sh"
  ms=$(_patch_now_ms)
  _patch_sleep_until_ms $((ms + 120))
  end=$(_patch_now_ms)
  elapsed=$((end - ms))
  [ "$elapsed" -ge 120 ] || { echo "early=$elapsed"; exit 1; }
  [ "$elapsed" -lt 700 ] || { echo "late=$elapsed"; exit 1; }
  echo "slept=$elapsed"
' _ "$ROOT"
assert_rc "PATCH deadline sleep is accurate and bounded" 0
assert_contains "PATCH deadline sleep reports elapsed time" "slept=" "$LAST_OUT"
prompt_line=$(grep -n 'Press Enter when ready' "$ROOT/pipeline/stages/20-boot.sh" | head -1 | cut -d: -f1)
apply_line=$(grep -n 'host_apply_profile "$PROFILE" "$request_dir"' "$ROOT/pipeline/stages/20-boot.sh" | head -1 | cut -d: -f1)
[ -n "$prompt_line" ] && [ -n "$apply_line" ] && [ "$prompt_line" -lt "$apply_line" ] &&
  ok "stage 20 asks for operator readiness before applying the USB profile" ||
  not_ok "stage 20 prompts after applying the USB profile" "prompt=$prompt_line apply=$apply_line"
grep -qF '"${SUDO[@]}" udevadm trigger --subsystem-match=usb 2>/dev/null || true' "$ROOT/pipeline/lib.sh" &&
  ok "host profile uses the system-wide USB trigger from the successful run" ||
  not_ok "host profile trigger no longer matches the successful run"
grep -qF '"${SUDO[@]}" udevadm trigger --subsystem-match=usb 2>/dev/null || true' "$ROOT/pipeline/engine/boot-engine.sh" &&
  ok "engine profile uses the system-wide USB trigger from the successful run" ||
  not_ok "engine profile trigger no longer matches the successful run"

# The logging convention must keep operator actions separate from context.
grep -q 'notify_action()' "$ROOT/lib/notify.sh" &&
  grep -q 'notify_action pipeline "$question' "$ROOT/pipeline/lib.sh" &&
  ok "operator prompts use the ACTION log level" ||
  not_ok "operator prompts use the ACTION log level"
run_cmd bash -c '
  . "$1/pipeline/lib.sh"
  usb_has_product() { [ "$1" = 1014 ]; }
  wait_product_absent 1014 0 test
' _ "$ROOT"
assert_rc "wait_product_absent times out while 1014 is present" 1
assert_contains "wait_product_absent names the stuck product" "05ac:1014" "$LAST_OUT"
run_cmd bash -c '
  . "$1/pipeline/lib.sh"
  usb_has_product() { return 1; }
  wait_product_absent 1014 2 test
' _ "$ROOT"
assert_rc "wait_product_absent succeeds when 1014 is gone" 0
grep -q 'wait_product_absent 1014' "$ROOT/pipeline/stages/50-poweroff.sh" &&
  grep -q 'POWEROFF_WAIT_SECONDS:-300' "$ROOT/pipeline/stages/50-poweroff.sh" &&
  ok "stage 50 waits for the iPad power-off with a 300s limit" ||
  not_ok "stage 50 waits for the iPad power-off with a 300s limit"
grep -q -- '-- system --' "$ROOT/scripts/core/hwcheck-baseline.sh" &&
  grep -q 'baseline summary' "$ROOT/pipeline/stages/30-guest-verify.sh" &&
  ok "stage 30 labels failed units and prints a summary" ||
  not_ok "stage 30 labels failed units and prints a summary"

# ---------------------------------------------------------------------------
# 11. Surplus tools are archived; active scripts stay in scripts/
# ---------------------------------------------------------------------------
for old in scripts/legacy scripts/hardware scripts/bin; do
  [ ! -e "$ROOT/$old" ] || not_ok "archived dir still active: $old"
done
[ ! -e "$ROOT/scripts/legacy" ] && [ ! -e "$ROOT/scripts/hardware" ] && [ ! -e "$ROOT/scripts/bin" ] &&
  ok "surplus tools moved out of active scripts/" || not_ok "surplus tools still under scripts/"
[ -f "$ROOT/archive/README.md" ] &&
  [ -f "$ROOT/archive/scripts/legacy/legacy-auto-guard.sh" ] &&
  [ -f "$ROOT/archive/scripts/hardware/experiment-monitor.sh" ] &&
  [ -f "$ROOT/archive/scripts/image/orchard-install-disk.sh" ] &&
  [ -f "$ROOT/archive/scripts/bin/orchard" ] &&
  ok "archived tools preserved under archive/" || not_ok "archived tools missing from archive/"

# ---------------------------------------------------------------------------
printf '\n# %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
