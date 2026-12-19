#!/usr/bin/env bash
# Internal boot engine. Never run this directly: pipeline/run.sh stage 20
# starts it through scripts/core/boot-ipad.sh with PIPELINE_ENGINE_CALL=1.
#
# One job: on an already-present 05ac:1227 DFU device, apply the selected USB
# profile, run read-only preflight, start Orchard exactly once, show the
# gaster/iBSS stages, and keep serving the disk image until Orchard exits.
#
# Contract:
#   - pipeline/run.sh owns state/pipeline.lock and state/pipeline-state.env;
#     this engine takes no second lock and writes no checkpoint.
#   - fd 9 (the pipeline lock) is closed on entry.
#   - logs go under PIPELINE_LOG_DIR, which run.sh exports.
#   - MODE, PROFILE and IMAGE are inputs; disk mode never falls back to
#     low-memory. Only the verified v3 image is selected by default.
#
# Exit: 0 when pwned DFU/iBSS was reached (or the launcher ended cleanly),
#       1 otherwise. The caller decides what a failure means; never retry here.
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$ROOT" || exit 1

# shellcheck source=../../lib/notify.sh
. "$ROOT/lib/notify.sh"
# shellcheck source=../../lib/usb.sh
. "$ROOT/lib/usb.sh"
# shellcheck source=../../lib/cpu.sh
. "$ROOT/lib/cpu.sh"
# shellcheck source=../../lib/patch.sh
. "$ROOT/lib/patch.sh"
# shellcheck source=../../lib/image.sh
. "$ROOT/lib/image.sh"

SCOPE=engine
MODE=${MODE:-}
PROFILE=${PROFILE:-baseline}
IMAGE=${IMAGE:-}
WAIT_SECONDS=${WAIT_SECONDS:-120}
MFI_WATCH_SECONDS=${MFI_WATCH_SECONDS:-150}
STATUS_FILE=${PIPELINE_ENGINE_STATUS_FILE:-}
PROFILE_DEFERRED=${PIPELINE_PROFILE_DEFERRED:-0}
PROFILE_REQUEST=${PIPELINE_PROFILE_REQUEST:-}
PROFILE_ACK=${PIPELINE_PROFILE_ACK:-}
PROFILE_PARENT=${PIPELINE_PROFILE_PARENT_PID:-}

# Refuse direct use before creating a log directory or touching host state.
if [ "${PIPELINE_ENGINE_CALL:-0}" != "1" ] ||
   [ "${PIPELINE_LOCK_HELD:-0}" != "1" ] ||
   [ "${PIPELINE_STAGE_NAME:-}" != "20-boot" ]; then
  printf 'boot-engine: internal; only pipeline stage 20-boot may run it\n' >&2
  exit 1
fi
# The parent run.sh holds state/pipeline.lock on fd 9. Do not keep it open for
# the lifetime of Orchard.
exec 9>&- 2>/dev/null || true

STAMP=$(date +%Y%m%d-%H%M%S)
PIPELINE_LOG_DIR=${PIPELINE_LOG_DIR:-$ROOT/logs/pipeline/engine-$STAMP}
mkdir -p "$PIPELINE_LOG_DIR" || exit 1
ORCHARD_LOG=$PIPELINE_LOG_DIR/orchard-$STAMP.log
WATCH_LOG=$PIPELINE_LOG_DIR/usb-watch-$STAMP.log
KERNEL_LOG=$PIPELINE_LOG_DIR/kernel-watch-$STAMP.log
MFI_BLOCK=/run/modprobe.d/99-orchard-no-mfi.conf
AUTOPROBE=/sys/bus/usb/drivers_autoprobe
DFU_NODE=""
TAIL_PID=""
WATCH_PID=""
KERNEL_PID=""
MFI_WATCH_MARK=""
AUTOPROBE_SAVED=""
SUDO=()

log() { notify_info "$SCOPE" "$*"; }
warn() { notify_warn "$SCOPE" "$*"; }
die() { notify_fail "$SCOPE" "$*"; exit 1; }

case "$MODE" in
  reference|disk) ;;
  *) die "MODE must be reference or disk (got '${MODE:-unset}')" ;;
esac
case "$PROFILE" in
  baseline|minimal) ;;
  *) die "PROFILE must be baseline or minimal (got '$PROFILE')" ;;
esac
if [ "$MODE" = disk ]; then
  if [ -z "$IMAGE" ]; then
    IMAGE=$(image_default) || true
  fi
  [ -n "$IMAGE" ] ||
    die "disk mode has no image; set IMAGE to the verified v3 build"
  [ -f "$IMAGE" ] || die "selected disk image does not exist: $IMAGE"
  IMAGE=$(realpath -- "$IMAGE")
fi

kill_tree() {
  local pid=$1 child
  [ -n "$pid" ] || return 0
  for child in $(pgrep -P "$pid" 2>/dev/null); do
    kill_tree "$child"
  done
  kill "$pid" 2>/dev/null || true
}

cleanup() {
  patch_stop_helper
  [ -n "${TAIL_PID:-}" ] && kill_tree "$TAIL_PID"
  pkill -f "tail .* -F .*$ORCHARD_LOG" 2>/dev/null || true
  [ -n "${WATCH_PID:-}" ] && kill_tree "$WATCH_PID"
  [ -n "${KERNEL_PID:-}" ] && kill_tree "$KERNEL_PID"
  if [ -n "${MFI_WATCH_MARK:-}" ]; then
    "${SUDO[@]}" pkill -f "$MFI_WATCH_MARK" 2>/dev/null || true
    MFI_WATCH_MARK=""
  fi
  if [ -n "${AUTOPROBE_SAVED:-}" ]; then
    printf '%s\n' "$AUTOPROBE_SAVED" |
      "${SUDO[@]}" tee "$AUTOPROBE" >/dev/null 2>&1 || true
    AUTOPROBE_SAVED=""
  fi
  TAIL_PID=""
  WATCH_PID=""
  KERNEL_PID=""
}
finish() {
  local rc=$?
  trap - EXIT INT TERM
  cleanup
  if [ -n "$STATUS_FILE" ]; then
    printf '%s\n' "$rc" >"$STATUS_FILE" 2>/dev/null || true
  fi
  exit "$rc"
}
trap finish EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

need_root() {
  [ "$(id -u)" -eq 0 ] && { SUDO=(); return 0; }
  command -v sudo >/dev/null 2>&1 || die "sudo is required for host setup"
  if ! sudo -n true 2>/dev/null; then
    [ -t 0 ] || die "sudo password needed but stdin is not a terminal"
    sudo -v || die "sudo authentication failed"
  fi
  SUDO=(sudo)
}

count_product() {
  local want=$1 n
  n=$(usb_product_dirs "$want" | wc -l)
  printf '%s\n' "$n"
}

find_dfu() {
  local dirs count
  dirs=$(usb_product_dirs 1227)
  count=$(printf '%s\n' "$dirs" | grep -c . || true)
  [ "$count" -eq 1 ] || return 1
  printf '%s\n' "$dirs"
}

host_prepare() {
  local rule=/run/udev/rules.d/70-orchard-installer.rules
  local bad
  for bad in /run/udev/rules.d/71-orchard-unbind-mfi.rules /etc/udev/rules.d/71-orchard-unbind-mfi.rules; do
    [ -e "$bad" ] && die "rule 71 is present and breaks checkra1n: $bad"
  done
  if [ ! -f "$rule" ] || ! cmp -s "$ROOT/scripts/core/orchard-rule.users" "$rule"; then
    need_root
    "${SUDO[@]}" install -D -m 0644 "$ROOT/scripts/core/orchard-rule.users" "$rule" ||
      die "could not install rule 70"
    "${SUDO[@]}" udevadm control --reload-rules 2>/dev/null || true
    "${SUDO[@]}" udevadm trigger --action=add --subsystem-match=usb --attr-match=idVendor=05ac 2>/dev/null || true
  fi
  if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
    need_root
    "${SUDO[@]}" systemctl stop usbmuxd.service ||
      die "could not stop usbmuxd"
  fi
}

set_autoprobe() {
  local value=$1 current
  need_root
  current=$(cat "$AUTOPROBE" 2>/dev/null || echo '?')
  if [ -z "$AUTOPROBE_SAVED" ]; then
    AUTOPROBE_SAVED=$current
  fi
  printf '%s\n' "$value" | "${SUDO[@]}" tee "$AUTOPROBE" >/dev/null 2>&1 ||
    die "could not write $AUTOPROBE=$value"
  log "drivers_autoprobe: $current -> $(cat "$AUTOPROBE" 2>/dev/null || echo '?')"
}

restore_autoprobe() {
  [ -n "${AUTOPROBE_SAVED:-}" ] || return 0
  printf '%s\n' "$AUTOPROBE_SAVED" |
    "${SUDO[@]}" tee "$AUTOPROBE" >/dev/null 2>&1 || true
  log "drivers_autoprobe restored to $AUTOPROBE_SAVED"
  AUTOPROBE_SAVED=""
}

mfi_loaded() { lsmod 2>/dev/null | awk '$1 == "apple_mfi_fastcharge" { found = 1 } END { exit !found }'; }

mfi_bound() {
  readlink "$1/driver" 2>/dev/null | grep -q 'apple-mfi-fastcharge'
}

block_mfi() {
  need_root
  "${SUDO[@]}" mkdir -p /run/modprobe.d || die "mkdir /run/modprobe.d failed"
  printf 'install apple_mfi_fastcharge /bin/false\n' |
    "${SUDO[@]}" tee "$MFI_BLOCK" >/dev/null || die "could not write $MFI_BLOCK"
  log "MFI auto-load blocked: $MFI_BLOCK"
}

unblock_mfi() {
  [ -e "$MFI_BLOCK" ] || return 0
  need_root
  "${SUDO[@]}" rm -f "$MFI_BLOCK" || true
  log "MFI auto-load block removed"
}

unload_mfi() {
  need_root
  block_mfi
  if mfi_loaded; then
    "${SUDO[@]}" modprobe -r apple_mfi_fastcharge 2>/dev/null ||
      "${SUDO[@]}" rmmod apple_mfi_fastcharge 2>/dev/null || true
    sleep 0.5
  fi
  if mfi_bound "$DFU_DIR"; then
    printf '%s\n' "$(basename "$DFU_DIR")" |
      "${SUDO[@]}" tee /sys/bus/usb/drivers/apple-mfi-fastcharge/unbind \
      >/dev/null 2>&1 || true
    sleep 0.2
  fi
  mfi_bound "$DFU_DIR" &&
    die "apple_mfi_fastcharge is still bound to $(basename "$DFU_DIR")"
  log "apple_mfi_fastcharge unloaded/unbound"
}

start_mfi_watch() {
  # The engine runs detached, without a terminal. A minimal-profile run still
  # needs this watcher, but it cannot answer a sudo prompt here: skip it when
  # root is not already available (the stage applied the minimal profile:
  # the module is blocked and autoprobe=0, so a rebind is not expected).
  if [ "$(id -u)" -ne 0 ] && ! sudo -n true 2>/dev/null; then
    warn "MFI watcher unavailable without root; continuing without it (module blocked, autoprobe=0)"
    return 0
  fi
  need_root
  MFI_WATCH_MARK="pipeline-mfi-watch-$$"
  cpu_housekeeping "${SUDO[@]}" sh -c '
    dev=$1; n=$2; mark=$3
    : "$mark"
    i=0
    while [ "$i" -lt "$n" ]; do
      drv=$(readlink "/sys/bus/usb/devices/$dev/driver" 2>/dev/null || true)
      case "$drv" in
        *apple-mfi-fastcharge*)
          printf "%s\n" "$dev" > /sys/bus/usb/drivers/apple-mfi-fastcharge/unbind 2>/dev/null || true
          ;;
      esac
      sleep 0.1
      i=$((i + 1))
    done
  ' sh "$(basename "$DFU_DIR")" "$((MFI_WATCH_SECONDS * 10))" "$MFI_WATCH_MARK" &
}

start_watchdog() {
  local interval=${BOOT_WATCHDOG_INTERVAL:-0.5}
  : >"$WATCH_LOG"
  : >"$KERNEL_LOG"
  (
    cpu_pin_self
    trap 'printf "%s WATCHDOG stop\n" "$(date +%H:%M:%S.%3N)" >>"$WATCH_LOG"; exit 0' TERM INT
    local ts line sig prev="" last_beat=0 found d q
    printf '%s WATCHDOG start host_kernel=%s uptime=%s old_scheme_first=%s use_both_schemes=%s\n' \
      "$(date +%H:%M:%S.%3N)" "$(uname -r)" "$(cat /proc/uptime 2>/dev/null | awk '{print $1}')" \
      "$(cat /sys/module/usbcore/parameters/old_scheme_first 2>/dev/null || echo '?')" \
      "$(cat /sys/module/usbcore/parameters/use_both_schemes 2>/dev/null || echo '?')" >>"$WATCH_LOG"
    if [ -r /run/udev/rules.d/70-orchard-installer.rules ]; then
      printf '%s WATCHDOG rule70 present old_scheme_rule=%s\n' "$(date +%H:%M:%S.%3N)" \
        "$(grep -q 'port/quirks' /run/udev/rules.d/70-orchard-installer.rules && echo yes || echo no)" >>"$WATCH_LOG"
    else
      printf '%s WATCHDOG rule70 missing\n' "$(date +%H:%M:%S.%3N)" >>"$WATCH_LOG"
    fi
    for q in /sys/bus/usb/devices/usb*/[0-9]*-0:1.0/usb*-port*/quirks; do
      [ -r "$q" ] || continue
      printf '%s WATCHDOG port %s quirks=%s\n' "$(date +%H:%M:%S.%3N)" "$(basename "$(dirname "$q")")" "$(cat "$q" 2>/dev/null)" >>"$WATCH_LOG"
    done
    if command -v journalctl >/dev/null 2>&1; then
      journalctl -k -n 100 --no-pager 2>/dev/null |
        grep -E 'usb [0-9]+-[0-9]+|apple-mfi|usbfs|PWND' | tail -30 |
        sed "s/^/$(date +%H:%M:%S.%3N) KERNEL-RECENT /" >>"$WATCH_LOG"
    fi
    while :; do
      ts=$(date +%H:%M:%S.%3N)
      sig=""
      found=0
      for d in /sys/bus/usb/devices/*; do
        [ -r "$d/idVendor" ] || continue
        [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
        found=1
        line="dev=$(basename "$d") product=$(cat "$d/idProduct" 2>/dev/null || echo '?') driver=$(readlink "$d/driver" 2>/dev/null | sed 's#.*/##' || echo none)"
        q=$(readlink -f "$d/port" 2>/dev/null || true)
        if [ -n "$q" ]; then
          [ -r "$q/quirks" ] && line="$line port_quirks=$(cat "$q/quirks" 2>/dev/null || echo '?')"
          [ -r "$q/disable" ] && line="$line port_disable=$(cat "$q/disable" 2>/dev/null || echo '?')"
        fi
        sig="$sig $line"
      done
      [ "$found" -eq 1 ] || sig=" dev=none"
      local mfi ap
      mfi=$(lsmod 2>/dev/null | awk '$1 == "apple_mfi_fastcharge" { print "loaded"; exit }')
      [ -n "$mfi" ] || mfi=unloaded
      ap=$(cat "$AUTOPROBE" 2>/dev/null || echo '?')
      sig="$sig mfi=$mfi autoprobe=$ap"
      if [ "$sig" != "$prev" ] || [ $((SECONDS - last_beat)) -ge 5 ]; then
        printf '%s %s\n' "$ts" "$sig" >>"$WATCH_LOG"
        prev=$sig
        last_beat=$SECONDS
      fi
      sleep "$interval"
    done
  ) &
  WATCH_PID=$!
  if command -v journalctl >/dev/null 2>&1; then
    cpu_housekeeping journalctl -k -f -n 0 --no-pager >"$KERNEL_LOG" 2>&1 &
    KERNEL_PID=$!
  fi
}

apply_profile() {
  need_root
  if [ "$PROFILE" = baseline ]; then
    # Proven 06:58 sequence: autoprobe forced/verified 1, no MFI block, one
    # rmmod, udev reload/trigger, sleep 1, launch. Do not unbind after the
    # re-enumeration; the successful run had MFI bound during gaster.
    # set_autoprobe saves the previous value so cleanup/--cleanup restores it.
    unblock_mfi
    set_autoprobe 1 || die "could not force $AUTOPROBE=1"
    log "baseline: autoprobe is $(cat "$AUTOPROBE" 2>/dev/null || echo '?') (must be 1)"
    "${SUDO[@]}" rmmod apple_mfi_fastcharge 2>/dev/null || true
    "${SUDO[@]}" udevadm control --reload 2>/dev/null || true
    "${SUDO[@]}" udevadm trigger --subsystem-match=usb 2>/dev/null || true
    sleep 1
    log "baseline: one rmmod + udev reload/trigger + sleep 1; MFI watcher off, USB log watchdog separate"
  else
    # Comparison profile: autoprobe=0 + MFI block. It failed on 7.3.6 at
    # 18:22; keep it selectable, but it is not the default.
    block_mfi
    set_autoprobe 0 || die "could not set $AUTOPROBE=0"
    "${SUDO[@]}" rmmod apple_mfi_fastcharge 2>/dev/null || true
    "${SUDO[@]}" udevadm control --reload 2>/dev/null || true
    "${SUDO[@]}" udevadm trigger --subsystem-match=usb 2>/dev/null || true
    sleep 1
    if mfi_bound "$DFU_DIR"; then
      printf '%s\n' "$(basename "$DFU_DIR")" |
        "${SUDO[@]}" tee /sys/bus/usb/drivers/apple-mfi-fastcharge/unbind \
        >/dev/null 2>&1 || true
    fi
    log "minimal: autoprobe=0 + MFI block + rmmod + udev reload/trigger + sleep 1"
  fi
}

run_preflight() {
  MODE="$MODE" PROFILE="$PROFILE" IMAGE="$IMAGE" \
    PREFLIGHT_CONTEXT=post-usb ORCHARD_ALLOW_MFI=1 \
    "$ROOT/scripts/core/preflight-ipad-boot.sh"
}

# --- preconditions ---------------------------------------------------------
notify_section "boot engine $STAMP"
log "mode=$MODE profile=$PROFILE image=${IMAGE:-none}"
log "logs: $PIPELINE_LOG_DIR"
log "launch log: $ORCHARD_LOG"

if [ -n "$(pgrep -af '[o]rchard(-[a-z]+)?[[:space:]]+launch([[:space:]]|$)' 2>/dev/null || true)" ]; then
  die "an Orchard launcher is already running; one launch at a time"
fi

host_prepare

log "waiting for exactly one 05ac:1227 DFU device (up to ${WAIT_SECONDS}s)"
deadline=$((SECONDS + WAIT_SECONDS))
while :; do
  if find_dfu >/dev/null 2>&1; then
    DFU_DIR=$(find_dfu)
    break
  fi
  if [ "$SECONDS" -ge "$deadline" ]; then
    count=$(count_product 1227)
    die "no single DFU device after ${WAIT_SECONDS}s (05ac:1227 count=$count)"
  fi
  sleep 1
done

DFU_NODE=$(usb_node_for "$DFU_DIR")
log "DFU: $DFU_DIR serial=$(cat "$DFU_DIR/serial" 2>/dev/null || echo unknown) node=$DFU_NODE"
log_old_scheme() {
  local q value
  q=$(readlink -f "$DFU_DIR/port" 2>/dev/null || true)
  q="$q/quirks"
  value=$(cat "$q" 2>/dev/null || true)
  case "$value" in
    ''|*[!0-9a-fA-F]*) warn "USB port: quirks unreadable at $q" ;;
    *)
      if [ $((0x$value & 1)) -eq 1 ]; then
        log "USB port: old enumeration scheme on ($(basename "$DFU_DIR") quirks=$value)"
      else
        warn "USB port: old enumeration scheme OFF ($(basename "$DFU_DIR") quirks=$value)"
      fi
      ;;
  esac
}
log_old_scheme

if [ ! -w "$DFU_NODE" ]; then
  need_root
  "${SUDO[@]}" udevadm trigger --action=add --subsystem-match=usb \
    --attr-match=idVendor=05ac 2>/dev/null || true
  sleep 0.5
fi
[ -w "$DFU_NODE" ] || die "DFU node is not writable: $DFU_NODE (rule 70 missing?)"

if [ "$PROFILE_DEFERRED" = "1" ]; then
  # Read-only preflight first; then ask the foreground stage to apply the USB
  # profile while this detached engine waits. This restores the proven order
  # "preflight -> profile -> launch" without needing a TTY here.
  if ! run_preflight; then
    die "preflight failed before requesting the USB profile"
  fi
  [ -n "$PROFILE_REQUEST" ] && [ -n "$PROFILE_ACK" ] ||
    die "profile handshake paths are missing"
  log "preflight done; requesting $PROFILE profile from stage 20"
  printf '%s\n' "$DFU_DIR" >"$PROFILE_REQUEST"
  deadline=$((SECONDS + 180))
  while [ ! -s "$PROFILE_ACK" ]; do
    if [ -n "$PROFILE_PARENT" ] && ! kill -0 "$PROFILE_PARENT" 2>/dev/null; then
      die "stage 20 exited before applying the USB profile"
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      die "timed out waiting for stage 20 to apply the USB profile"
    fi
    sleep 0.2
  done
  log "profile $PROFILE applied by stage 20; launching immediately"
elif [ "${PIPELINE_PROFILE_PREPARED:-0}" = "1" ]; then
  log "profile $PROFILE already applied by stage 20; no privileged setup here"
  if ! run_preflight; then
    die "preflight failed; profile was prepared by the parent stage"
  fi
else
  apply_profile
  if ! run_preflight; then
    if [ "$PROFILE" = minimal ]; then
      die "preflight failed; minimal profile does not retry MFI"
    fi
    if mfi_loaded; then
      warn "MFI reloaded during preflight; blocking and unloading again"
      unload_mfi
      run_preflight || die "preflight failed after MFI unload"
    else
      die "preflight failed"
    fi
  fi
fi

sleep 0.3
log_old_scheme
if mfi_bound "$DFU_DIR"; then
  if [ "$PROFILE" = baseline ]; then
    warn "MFI is bound again in baseline profile; continuing to match the proven run"
  else
    die "MFI driver is still bound to $(basename "$DFU_DIR")"
  fi
fi

if [ -n "$(pgrep -af '[o]rchard(-[a-z]+)?[[:space:]]+launch([[:space:]]|$)' 2>/dev/null || true)" ]; then
  die "another Orchard launcher appeared; refusing to start a second one"
fi

# --- one launcher ----------------------------------------------------------
: >"$ORCHARD_LOG"
LAUNCH=()
if [ "$MODE" = disk ]; then
  export ORCHARD_PATCHED=${ORCHARD_PATCHED:-$HOME/.local/bin/orchard-disklog}
  [ -x "$ORCHARD_PATCHED" ] || die "patched disk binary missing: $ORCHARD_PATCHED"
  log "launch --disk $IMAGE"
  log "orchard: $ORCHARD_PATCHED sha256=$(sha256sum "$ORCHARD_PATCHED" 2>/dev/null | awk '{print $1}')"
  LAUNCH=("$ROOT/scripts/core/orchard-stable.sh" launch --disk "$IMAGE" \
    --busy-cpu --ibss --wait 0 --log "$ORCHARD_LOG")
else
  unset ORCHARD_PATCHED
  log "launch installed Orchard (reference)"
  LAUNCH=("$ROOT/scripts/core/orchard-stable.sh" launch --ibss \
    --busy-cpu --wait 0 --log "$ORCHARD_LOG")
fi
if patch_timing_is_auto; then
  log "PATCH timing: auto (hands off; Orchard port resets stay enabled)"
else
  log "PATCH timing: manual '$(patch_timing_value)'; Orchard port reset stays enabled (upstream default)"
fi

stage_watcher() {
  # Pin the watcher, tail and patch helper to the housekeeping core so they
  # never preempt gaster on its dedicated --busy-cpu core.
  cpu_pin_self
  patch_watch_reset
  tail -n +1 -F "$ORCHARD_LOG" 2>/dev/null | while IFS= read -r line; do
    patch_watch_line replug "$line"
  done
}

stdout_filter() {
  # Right side of the launcher pipe runs in its own subshell; pin only this
  # filter, never the engine or the Orchard launcher.
  cpu_pin_self
  local flap=0
  while IFS= read -r line; do
    case "$line" in
      *"Stage: PATCH"*|*"Unplug and replug"*)
        # stage_watcher owns the PATCH/replug guidance; avoid duplicate actions.
        ;;
      *"device left DFU mode"*)
        notify_fail replug "the iPad left DFU; power it off completely and re-enter DFU from off"
        ;;
      *"USB now: Normal"*)
        notify_fail replug "the iPad booted normal iOS; stop, power off and re-enter DFU from off"
        ;;
      *"connection dropped"*)
        if usb_has_product 1014; then
          if [ "$flap" -eq 0 ]; then
            flap=1
            notify_action orchard "USB 05ac:1014 is still present (NBD flap); do not replug"
          fi
        else
          flap=0
          notify_action orchard "USB really disappeared; follow the replug guidance"
        fi
        ;;
      *"has its disk"*)
        [ "$flap" -eq 1 ] || notify_info orchard "$line"
        ;;
      *)
        notify_info orchard "$line"
        ;;
    esac
  done
}

if [ "$PROFILE" = minimal ]; then
  start_mfi_watch
  log "MFI watcher active for ${MFI_WATCH_SECONDS}s"
fi
if [ "${BOOT_WATCHDOG:-1}" != "0" ]; then
  start_watchdog
  log "USB/kernel watchdog active: $WATCH_LOG + $KERNEL_LOG"
else
  log "USB/kernel watchdog disabled (BOOT_WATCHDOG=0)"
fi
# The old proven flow always tailed the Orchard run log so PATCH/replug was
# visible. Keep only that lightweight watcher for baseline.
# The engine runs with the frozen route; make the helper pid path unique to
# this run and drop any stale helper file before starting the watcher.
PATCH_HELPER_PID_FILE="$PIPELINE_LOG_DIR/replug-helper.pid"
rm -f "$PATCH_HELPER_PID_FILE"
(stage_watcher) &
TAIL_PID=$!
log "PATCH watcher active; tailing $ORCHARD_LOG"

if patch_timing_is_auto; then
  notify_action replug "at PATCH: keep hands off the cable; Orchard resets USB and the port itself; follow the device-state ACTION"
else
  notify_action replug "at PATCH: follow the manual countdown ACTION: unplug, plug back, unplug again, plug back; never press Enter at a recovery prompt"
fi
log "starting Orchard at $(date -Is)"
"${LAUNCH[@]}" 2>&1 | stdout_filter
status=${PIPESTATUS[0]}

sleep 0.5

log "Orchard exited $status at $(date -Is)"
log "run log: $ORCHARD_LOG"
if grep -q 'Now you can boot untrusted images' "$ORCHARD_LOG" 2>/dev/null ||
   grep -qE 'ibss: Sending the patched iBSS|ibss: Starting m1n1' "$ORCHARD_LOG" 2>/dev/null; then
  notify_ok "$SCOPE" "reached pwned DFU/iBSS"
  exit 0
fi
notify_fail "$SCOPE" "no pwned DFU/iBSS evidence; see $ORCHARD_LOG"
exit 1
