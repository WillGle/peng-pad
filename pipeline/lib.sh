#!/usr/bin/env bash
# Shared state, host, USB and launcher helpers for the staged pipeline.
# Source this file from pipeline/run.sh and pipeline/stages/*.sh.
# Do not execute it directly, and do not call pipeline_init from a debug script.
#
# Files:
#   state/pipeline-state.env   current run + checkpoint + launcher record
#   state/pipeline-host.env    reversible host changes made by this pipeline
#   state/pipeline-history.log append-only run/stage history
#   state/pipeline.lock        held on fd 9 by pipeline/run.sh
#   logs/pipeline/<run-id>/    one log per stage attempt

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
STATE_DIR="$ROOT/state"
LOG_DIR="$ROOT/logs"
PIPELINE_LOG_ROOT="$LOG_DIR/pipeline"
STATE_FILE="$STATE_DIR/pipeline-state.env"
HOST_STATE_FILE="$STATE_DIR/pipeline-host.env"
HISTORY_FILE="$STATE_DIR/pipeline-history.log"
LOCK_FILE="$STATE_DIR/pipeline.lock"
MANIFEST="$ROOT/pipeline/stages.tsv"
MFI_BLOCK_FILE=/run/modprobe.d/99-orchard-no-mfi.conf
AUTOPROBE_FILE=/sys/bus/usb/drivers_autoprobe
RULE_70=/run/udev/rules.d/70-orchard-installer.rules
RULE_70_ETC=/etc/udev/rules.d/70-orchard-installer.rules
RULE_71=/run/udev/rules.d/71-orchard-unbind-mfi.rules
RULE_71_ETC=/etc/udev/rules.d/71-orchard-unbind-mfi.rules
PASSWORD_FILE=${PASSWORD_FILE:-$ROOT/secrets/password.txt}
PIN_FILE=${PIN_FILE:-$ROOT/secrets/pin.txt}
ENGINE_WRAPPER=$ROOT/scripts/core/boot-ipad.sh
INSTALL_SCRIPT=$ROOT/scripts/core/ibss-install-pty.sh
WIPE_SCRIPT=$ROOT/scripts/core/wipe-asp0n1.sh
ORCHARD_STABLE=$ROOT/scripts/core/orchard-stable.sh

# shellcheck source=../lib/notify.sh
. "$ROOT/lib/notify.sh"
# shellcheck source=../lib/usb.sh
. "$ROOT/lib/usb.sh"
# shellcheck source=../lib/cpu.sh
. "$ROOT/lib/cpu.sh"
# shellcheck source=../lib/patch.sh
. "$ROOT/lib/patch.sh"
# shellcheck source=../lib/net.sh
. "$ROOT/lib/net.sh"
# shellcheck source=../lib/guest.sh
. "$ROOT/lib/guest.sh"
# shellcheck source=../lib/image.sh
. "$ROOT/lib/image.sh"
# shellcheck source=../lib/state.sh
. "$ROOT/lib/state.sh"

PIPELINE_STAGES=()
PIPELINE_SCRIPTS=()
PIPELINE_RESPONSIBILITIES=()
PIPELINE_DEBUG=()
PIPELINE_WORKFLOWS=()

pipeline_manifest_load() {
  local workflow name script responsibility debug
  PIPELINE_STAGES=()
  PIPELINE_SCRIPTS=()
  PIPELINE_RESPONSIBILITIES=()
  PIPELINE_DEBUG=()
  PIPELINE_WORKFLOWS=()
  [ -r "$MANIFEST" ] || {
    notify_fail pipeline "stage manifest missing: $MANIFEST"
    return 1
  }
  while IFS=$'\t' read -r workflow name script responsibility debug || [ -n "${workflow:-}" ]; do
    case "$workflow" in
      ''|'#'*) continue ;;
    esac
    PIPELINE_WORKFLOWS+=("${workflow:-boot}")
    PIPELINE_STAGES+=("$name")
    PIPELINE_SCRIPTS+=("${script:-$name.sh}")
    PIPELINE_RESPONSIBILITIES+=("${responsibility:-}")
    PIPELINE_DEBUG+=("${debug:-}")
  done <"$MANIFEST"
  if [ "${#PIPELINE_STAGES[@]}" -eq 0 ]; then
    notify_fail pipeline "stage manifest has no stages: $MANIFEST"
    return 1
  fi
  return 0
}

pipeline_manifest_load || true

stage_index() {
  local want=$1 i
  local -a matches=()
  for i in "${!PIPELINE_STAGES[@]}"; do
    [ "${PIPELINE_STAGES[$i]}" = "$want" ] && {
      printf '%s\n' "$i"
      return 0
    }
  done
  for i in "${!PIPELINE_STAGES[@]}"; do
    case "${PIPELINE_STAGES[$i]}" in
      "$want"*) matches+=("$i") ;;
    esac
  done
  if [ "${#matches[@]}" -eq 1 ]; then
    printf '%s\n' "${matches[0]}"
    return 0
  fi
  [ "${#matches[@]}" -gt 1 ] && return 2
  return 1
}

stage_name_at() { printf '%s\n' "${PIPELINE_STAGES[$1]:-}"; }
stage_script_at() { printf '%s\n' "${PIPELINE_SCRIPTS[$1]:-}"; }
stage_debug_at() { printf '%s\n' "${PIPELINE_DEBUG[$1]:-}"; }
stage_debug_for() {
  local want=$1 i
  for i in "${!PIPELINE_STAGES[@]}"; do
    [ "${PIPELINE_STAGES[$i]}" = "$want" ] && {
      printf '%s\n' "${PIPELINE_DEBUG[$i]:-}"
      return 0
    }
  done
}

stage_workflow_at() { printf '%s\n' "${PIPELINE_WORKFLOWS[$1]:-}"; }

# workflow_indexes <boot|install> : one global stage index per line.
workflow_indexes() {
  local want=$1 i
  for i in "${!PIPELINE_STAGES[@]}"; do
    [ "${PIPELINE_WORKFLOWS[$i]}" = "$want" ] && printf '%s\n' "$i"
  done
}

workflow_first_index() { workflow_indexes "$1" | head -1; }
workflow_last_index() { workflow_indexes "$1" | tail -1; }

pipeline_init() {
  mkdir -p "$STATE_DIR" "$PIPELINE_LOG_ROOT" || return 1
  [ -n "${PIPELINE_LOG_DIR:-}" ] && mkdir -p "$PIPELINE_LOG_DIR"
  return 0
}

# ---------------------------------------------------------------------------
# State file. Values are escaped, never sourced or eval'd. See lib/state.sh.
# ---------------------------------------------------------------------------

declare -A PSTATE=()

STATE_ORDER=(
  RUN_ID WORKFLOW MODE IMAGE PROFILE STAGE INDEX STATUS NOTE LOG UPDATED
  DFU_DIR DFU_SERIAL DFU_NODE
  ENGINE_PID ENGINE_START ENGINE_LOG ENGINE_SINCE
  BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK INSTALL_OK INSTALLED_BOOT_OK VERIFY_OK
)

state_load() {
  PSTATE=()
  kv_load_file "$STATE_FILE" PSTATE || return 1
  return 0
}

state_get() { printf '%s' "${PSTATE[$1]:-}"; }

state_put() { PSTATE[$1]=${2-}; }

state_save() {
  mkdir -p "$STATE_DIR" || return 1
  local tmp="$STATE_FILE.tmp.$$" key
  local -A seen=()
  {
    for key in "${STATE_ORDER[@]}"; do
      [ -n "${PSTATE[$key]+x}" ] || continue
      printf '%s=%s\n' "$key" "$(state_encode "${PSTATE[$key]}")"
      seen[$key]=1
    done
    for key in "${!PSTATE[@]}"; do
      [ -n "${seen[$key]:-}" ] && continue
      [[ $key =~ ^[A-Z][A-Z0-9_]*$ ]] || continue
      printf '%s=%s\n' "$key" "$(state_encode "${PSTATE[$key]}")"
    done
  } >"$tmp" && mv -f "$tmp" "$STATE_FILE"
}

state_set() {
  state_load || PSTATE=()
  state_put "$1" "${2-}"
  state_save
}

state_reset_run() {
  PSTATE=()
  state_put RUN_ID "${PIPELINE_RUN_ID:-}"
  state_put WORKFLOW "${PIPELINE_WORKFLOW:-boot}"
  state_put MODE "${MODE:-reference}"
  state_put IMAGE "${IMAGE:-}"
  state_put PROFILE "${PROFILE:-baseline}"
  state_save
}

# checkpoint_write <stage> <index> <status> <note> <log>
checkpoint_write() {
  local stage=$1 index=$2 status=$3 note=$4 log=$5
  note=${note//$'\n'/ }
  state_load || PSTATE=()
  state_put RUN_ID "${PIPELINE_RUN_ID:-$(state_get RUN_ID)}"
  state_put WORKFLOW "${PIPELINE_WORKFLOW:-$(state_get WORKFLOW)}"
  state_put MODE "${MODE:-$(state_get MODE)}"
  state_put IMAGE "${IMAGE:-$(state_get IMAGE)}"
  state_put PROFILE "${PROFILE:-$(state_get PROFILE)}"
  state_put STAGE "$stage"
  state_put INDEX "$index"
  state_put STATUS "$status"
  state_put NOTE "$note"
  state_put LOG "$log"
  state_put UPDATED "$(date -Is)"
  state_save
}

# checkpoint_load : reads the checkpoint into CP_* variables.
# Returns 1 when there is no checkpoint yet.
checkpoint_load() {
  CP_RUN_ID="" CP_WORKFLOW="" CP_MODE="" CP_IMAGE="" CP_PROFILE=""
  CP_STAGE="" CP_INDEX="" CP_STATUS="" CP_NOTE="" CP_LOG="" CP_UPDATED=""
  state_load || return 1
  CP_RUN_ID=$(state_get RUN_ID)
  CP_WORKFLOW=$(state_get WORKFLOW)
  CP_MODE=$(state_get MODE)
  CP_IMAGE=$(state_get IMAGE)
  CP_PROFILE=$(state_get PROFILE)
  CP_STAGE=$(state_get STAGE)
  CP_INDEX=$(state_get INDEX)
  CP_STATUS=$(state_get STATUS)
  CP_NOTE=$(state_get NOTE)
  CP_LOG=$(state_get LOG)
  CP_UPDATED=$(state_get UPDATED)
  [ -n "$CP_STAGE" ] || return 1
  return 0
}

checkpoint_show() {
  if ! checkpoint_load; then
    notify_warn pipeline "no checkpoint yet; state file is $STATE_FILE"
    return 0
  fi
  notify_info pipeline "checkpoint: $CP_STAGE (index $CP_INDEX) status=$CP_STATUS"
  notify_info pipeline "config: mode=${CP_MODE:-?} profile=${CP_PROFILE:-?} image=${CP_IMAGE:-none}"
  notify_info pipeline "note: ${CP_NOTE:-none}"
  notify_info pipeline "log: ${CP_LOG:-none}"
  notify_info pipeline "updated: ${CP_UPDATED:-unknown}"
}

# checkpoint_mark <stage> <index> : prints ok|failed|running|done|todo.
checkpoint_mark() {
  local stage=$1 index=$2
  if ! checkpoint_load; then
    printf 'todo'
    return 0
  fi
  if [ "$stage" = "$CP_STAGE" ]; then
    case "$CP_STATUS" in
      ok) printf 'ok' ;;
      failed) printf 'failed' ;;
      running) printf 'running' ;;
      *) printf '%s' "${CP_STATUS:-unknown}" ;;
    esac
    return 0
  fi
  case "$CP_INDEX" in
    ''|*[!0-9]*) printf 'todo'; return 0 ;;
  esac
  if [ "$index" -lt "$CP_INDEX" ]; then
    printf 'done'
  else
    printf 'todo'
  fi
}

# ---------------------------------------------------------------------------
# History and logs
# ---------------------------------------------------------------------------

history_append() {
  mkdir -p "$STATE_DIR" || return 0
  printf '%s\t%s\t%s\t%s\n' \
    "$(date -Is)" "${PIPELINE_RUN_ID:-?}" "$1" "$2" >>"$HISTORY_FILE" 2>/dev/null || true
}

stage_log() {
  local name=$1 index=${2:-00}
  local dir=${PIPELINE_LOG_DIR:-$PIPELINE_LOG_ROOT/${PIPELINE_RUN_ID:-adhoc}}
  mkdir -p "$dir" || return 1
  printf '%s/%s-%s-%s.log\n' "$dir" "$index" "$name" "$(date +%H%M%S)"
}

# run_stage <name> <index> <script> [args...]
#   Runs the stage, tees its output to a unique log, records running/ok/failed.
#   It never retries by itself.
run_stage() {
  local name=$1 index=$2
  shift 2
  local log rc child
  log=$(stage_log "$name" "$index") || return 1
  local total=${#PIPELINE_STAGES[@]}

  checkpoint_write "$name" "$index" running "started" "$log"
  notify_step pipeline "stage $name ($((index + 1))/$total)"
  notify_info pipeline "log: $log"
  history_append "stage-start" "$name"

  # Keep the stage in the background so a trapped INT/TERM interrupts wait and
  # the trap can kill the whole child tree. `<&0` preserves the operator's
  # terminal as stdin; a plain background job would get /dev/null and break
  # ERASE/PATCH prompts.
  "$@" <&0 2>&1 | tee -a "$log" &
  child=$!
  wait "$child"
  rc=$?

  if [ "$rc" -eq 0 ]; then
    checkpoint_write "$name" "$index" ok "completed" "$log"
    notify_ok pipeline "stage $name done"
    history_append "stage-ok" "$name"
    return 0
  fi

  checkpoint_write "$name" "$index" failed "exit $rc" "$log"
  notify_fail pipeline "stage $name failed (exit $rc)"
  local debug
  debug=$(stage_debug_for "$name")
  [ -n "$debug" ] && notify_info pipeline "inspect: ./$debug"
  notify_action pipeline "change one variable, then retry: ./pipeline/run.sh --from $name"
  history_append "stage-failed" "$name exit=$rc"
  return "$rc"
}

# require_pipeline_parent : stages are internal. They run only from
# pipeline/run.sh after it acquired state/pipeline.lock (proved by the exported
# PIPELINE_LOCK_HELD=1), never as a second operator entry point.
require_pipeline_parent() {
  if [ "${PIPELINE_LOCK_HELD:-0}" != "1" ]; then
    notify_fail pipeline "stage scripts are internal; run ./pipeline/run.sh"
    notify_info pipeline "boot: ./pipeline/run.sh   install: ./pipeline/run.sh install"
    return 1
  fi
  return 0
}

confirm() {
  local question=$1 reply
  if [ "${PIPELINE_ASSUME_YES:-0}" = "1" ]; then
    notify_info pipeline "auto-confirm (PIPELINE_ASSUME_YES=1): $question"
    return 0
  fi
  if [ ! -t 0 ]; then
    notify_fail pipeline "interactive confirmation required: $question"
    notify_action pipeline "run in a terminal, or set PIPELINE_ASSUME_YES=1 for a physical-readiness prompt"
    return 1
  fi
  notify_action pipeline "$question [y/N]"
  printf '  > '
  read -r reply || reply=""
  [ "$reply" = "y" ] || [ "$reply" = "Y" ]
}

# ---------------------------------------------------------------------------
# Root helpers
# ---------------------------------------------------------------------------

SUDO=()

need_root() {
  SUDO=()
  [ "$(id -u)" -eq 0 ] && return 0
  command -v sudo >/dev/null 2>&1 || {
    notify_fail host "sudo is required for this host change"
    return 1
  }
  if sudo -n true 2>/dev/null; then
    SUDO=(sudo)
    return 0
  fi
  if [ -t 0 ]; then
    sudo -v || {
      notify_fail host "sudo authentication failed"
      return 1
    }
    SUDO=(sudo)
    return 0
  fi
  notify_fail host "sudo password needed; run in a terminal or configure NOPASSWD"
  return 1
}

host_write() {
  local path=$1 value=$2
  printf '%s\n' "$value" | "${SUDO[@]}" tee "$path" >/dev/null
}

# ---------------------------------------------------------------------------
# Reversible host changes (state/pipeline-host.env)
# ---------------------------------------------------------------------------

host_load() {
  H_RULE_INSTALLED=0
  H_USBMUXD_STOPPED=0
  H_AUTOPROBE_SAVED=""
  H_MFI_BLOCK=0
  H_MFI_WAS_LOADED=0
  H_MFI_UNLOADED=0
  H_LAST_CLEANUP=""
  H_UPDATED=""
  [ -s "$HOST_STATE_FILE" ] || return 1
  local -A h=()
  kv_load_file "$HOST_STATE_FILE" h || return 1
  H_RULE_INSTALLED=${h[H_RULE_INSTALLED]:-0}
  H_USBMUXD_STOPPED=${h[H_USBMUXD_STOPPED]:-0}
  H_AUTOPROBE_SAVED=${h[H_AUTOPROBE_SAVED]:-}
  H_MFI_BLOCK=${h[H_MFI_BLOCK]:-0}
  H_MFI_WAS_LOADED=${h[H_MFI_WAS_LOADED]:-0}
  H_MFI_UNLOADED=${h[H_MFI_UNLOADED]:-0}
  H_LAST_CLEANUP=${h[H_LAST_CLEANUP]:-}
  H_UPDATED=${h[H_UPDATED]:-}
  return 0
}

host_save() {
  mkdir -p "$STATE_DIR" || return 1
  H_UPDATED=$(date -Is)
  local tmp="$HOST_STATE_FILE.tmp.$$"
  {
    printf 'H_RULE_INSTALLED=%s\n' "$(state_encode "${H_RULE_INSTALLED:-0}")"
    printf 'H_USBMUXD_STOPPED=%s\n' "$(state_encode "${H_USBMUXD_STOPPED:-0}")"
    printf 'H_AUTOPROBE_SAVED=%s\n' "$(state_encode "${H_AUTOPROBE_SAVED:-}")"
    printf 'H_MFI_BLOCK=%s\n' "$(state_encode "${H_MFI_BLOCK:-0}")"
    printf 'H_MFI_WAS_LOADED=%s\n' "$(state_encode "${H_MFI_WAS_LOADED:-0}")"
    printf 'H_MFI_UNLOADED=%s\n' "$(state_encode "${H_MFI_UNLOADED:-0}")"
    printf 'H_LAST_CLEANUP=%s\n' "$(state_encode "${H_LAST_CLEANUP:-}")"
    printf 'H_UPDATED=%s\n' "$(state_encode "${H_UPDATED:-}")"
  } >"$tmp" && mv -f "$tmp" "$HOST_STATE_FILE"
}

host_set() {
  local key=$1 value=$2
  host_load
  case "$key" in
    RULE_INSTALLED) H_RULE_INSTALLED=$value ;;
    USBMUXD_STOPPED) H_USBMUXD_STOPPED=$value ;;
    AUTOPROBE_SAVED) H_AUTOPROBE_SAVED=$value ;;
    MFI_BLOCK) H_MFI_BLOCK=$value ;;
    MFI_WAS_LOADED) H_MFI_WAS_LOADED=$value ;;
    MFI_UNLOADED) H_MFI_UNLOADED=$value ;;
    LAST_CLEANUP) H_LAST_CLEANUP=$value ;;
    *) return 1 ;;
  esac
  host_save
}

host_autoprobe_read() { cat "$AUTOPROBE_FILE" 2>/dev/null || echo '?'; }

host_autoprobe_set() {
  local value=$1 current
  need_root || return 1
  host_load
  current=$(host_autoprobe_read)
  if [ -z "$H_AUTOPROBE_SAVED" ]; then
    H_AUTOPROBE_SAVED=$current
    host_save
  fi
  host_write "$AUTOPROBE_FILE" "$value" || return 1
  notify_info host "drivers_autoprobe: $current -> $(host_autoprobe_read)"
  [ "$(host_autoprobe_read)" = "$value" ]
}

host_autoprobe_restore() {
  host_load
  [ -n "$H_AUTOPROBE_SAVED" ] || return 0
  need_root || return 1
  host_write "$AUTOPROBE_FILE" "$H_AUTOPROBE_SAVED" || return 1
  notify_info host "drivers_autoprobe restored to $H_AUTOPROBE_SAVED"
  H_AUTOPROBE_SAVED=""
  host_save
}

host_mfi_loaded() { lsmod 2>/dev/null | awk '$1 == "apple_mfi_fastcharge" { found = 1 } END { exit !found }'; }

host_mfi_bound() {
  local dir=${1:-}
  [ -n "$dir" ] || return 1
  readlink "$dir/driver" 2>/dev/null | grep -q 'apple-mfi-fastcharge'
}

host_mfi_block_create() {
  need_root || return 1
  host_load
  "${SUDO[@]}" mkdir -p /run/modprobe.d || return 1
  printf 'install apple_mfi_fastcharge /bin/false\n' |
    "${SUDO[@]}" tee "$MFI_BLOCK_FILE" >/dev/null || return 1
  H_MFI_BLOCK=1
  host_save
  notify_info host "MFI auto-load blocked: $MFI_BLOCK_FILE"
}

host_mfi_block_remove() {
  need_root || return 1
  host_load
  "${SUDO[@]}" rm -f "$MFI_BLOCK_FILE" || return 1
  H_MFI_BLOCK=0
  host_save
  notify_info host "MFI auto-load block removed"
}

host_mfi_unload() {
  need_root || return 1
  host_load
  if host_mfi_loaded; then
    H_MFI_WAS_LOADED=1
    H_MFI_UNLOADED=1
    host_save
    "${SUDO[@]}" modprobe -r apple_mfi_fastcharge 2>/dev/null ||
      "${SUDO[@]}" rmmod apple_mfi_fastcharge 2>/dev/null || true
    sleep 0.5
  fi
  return 0
}

host_mfi_unbind() {
  local dir=$1 dev
  [ -n "$dir" ] || return 0
  dev=$(basename "$dir")
  host_mfi_bound "$dir" || return 0
  need_root || return 1
  printf '%s\n' "$dev" |
    "${SUDO[@]}" tee /sys/bus/usb/drivers/apple-mfi-fastcharge/unbind >/dev/null 2>&1 || true
  sleep 0.2
}

host_udev_reload() {
  need_root || return 1
  "${SUDO[@]}" udevadm control --reload 2>/dev/null ||
    "${SUDO[@]}" udevadm control --reload-rules 2>/dev/null || true
  # Restore the exact trigger used by the 20:21 successful run: a full USB
  # subsystem trigger. Do not narrow this to one vendor/product; the 20:21
  # setup and the 0.3.15 binary were frozen with this trigger.
  "${SUDO[@]}" udevadm trigger --subsystem-match=usb 2>/dev/null || true
}
# host_apply_profile <baseline|minimal> <dfu-sysfs-dir>
#   Apply the proven USB profile while the caller still has an interactive
#   terminal for sudo. The detached engine sets PIPELINE_PROFILE_PREPARED=1
#   and skips its own privileged profile step.
host_apply_profile() {
  local profile=$1 dfu=${2:-}
  case "$profile" in
    baseline)
      host_mfi_block_remove || return 1
      host_autoprobe_set 1 || return 1
      host_mfi_unload || return 1
      host_udev_reload || return 1
      sleep 1
      notify_info host "baseline profile applied: autoprobe=1, one MFI unload, udev reload/trigger"
      ;;
    minimal)
      host_mfi_block_create || return 1
      host_autoprobe_set 0 || return 1
      host_mfi_unload || return 1
      host_udev_reload || return 1
      sleep 1
      [ -n "$dfu" ] && host_mfi_unbind "$dfu" || true
      notify_info host "minimal profile applied: autoprobe=0, MFI block/unload, udev reload/trigger"
      ;;
    *)
      notify_fail host "unknown profile: $profile"
      return 1
      ;;
  esac
  return 0
}


host_rule_install() {
  need_root || return 1
  if [ -f "$RULE_70" ] && cmp -s "$ROOT/scripts/core/orchard-rule.users" "$RULE_70"; then
    notify_info host "rule 70 already installed"
    return 0
  fi
  "${SUDO[@]}" install -D -m 0644 "$ROOT/scripts/core/orchard-rule.users" "$RULE_70" || return 1
  host_set RULE_INSTALLED 1
  "${SUDO[@]}" udevadm control --reload-rules 2>/dev/null || true
  "${SUDO[@]}" udevadm trigger --action=add --subsystem-match=usb --attr-match=idVendor=05ac 2>/dev/null || true
  notify_ok host "installed rule 70: $RULE_70"
}

# host_old_scheme_enable <dfu-sysfs-dir>
#   Turn on bit 0 of the port quirks (USB_PORT_QUIRK_OLD_SCHEME) for this
#   device's USB port. A7 pwned BootROM fails enumeration under the new scheme
#   on some Linux hosts (Orchard #934); the udev rule normally sets this on
#   arrival, and this is the explicit pre-launch check/fallback.
host_old_scheme_enable() {
  local dir=${1:-} port quirks value new
  [ -n "$dir" ] || return 0
  port=$(readlink -f "$dir/port" 2>/dev/null || true)
  [ -n "$port" ] || return 0
  quirks="$port/quirks"
  if [ ! -r "$quirks" ]; then
    notify_warn host "USB port quirks not readable: $quirks"
    return 0
  fi
  value=$(cat "$quirks" 2>/dev/null || true)
  case "$value" in
    ''|*[!0-9a-fA-F]*)
      notify_warn host "USB port quirks unreadable: $quirks"
      return 0
      ;;
  esac
  if [ $((0x$value & 1)) -eq 1 ]; then
    notify_info host "USB port: old enumeration scheme on ($(basename "$dir") quirks=$value)"
    return 0
  fi
  need_root || return 1
  new=$(printf '%x' $((0x$value | 1)))
  if printf '%s\n' "$new" | "${SUDO[@]}" tee "$quirks" >/dev/null 2>&1; then
    notify_ok host "USB port: old enumeration scheme turned on ($(basename "$dir") quirks=$new)"
  else
    notify_warn host "could not set old enumeration scheme on $quirks"
  fi
  return 0
}

host_usbmuxd_stop() {
  systemctl is-active --quiet usbmuxd.service 2>/dev/null || return 0
  need_root || return 1
  "${SUDO[@]}" systemctl stop usbmuxd.service || return 1
  host_set USBMUXD_STOPPED 1
  notify_ok host "usbmuxd stopped (not restarted automatically)"
}

# host_cleanup [full|mfi]
#   Never touches rule 70. Does not restart usbmuxd.
host_cleanup() {
  local mode=${1:-full}
  need_root || return 1
  host_load

  if [ -e "$MFI_BLOCK_FILE" ] || [ "$H_MFI_BLOCK" = 1 ]; then
    host_mfi_block_remove || true
  fi
  if [ -n "$H_AUTOPROBE_SAVED" ]; then
    host_autoprobe_restore || true
  fi
  host_udev_reload || true

  if [ "$mode" = "mfi" ] || [ "$H_MFI_WAS_LOADED" = 1 ]; then
    "${SUDO[@]}" modprobe apple_mfi_fastcharge 2>/dev/null || true
    notify_info host "apple_mfi_fastcharge reloaded"
  fi

  host_load
  H_MFI_WAS_LOADED=0
  H_MFI_UNLOADED=0
  H_LAST_CLEANUP=$mode
  host_save
  notify_ok host "host cleanup complete ($mode)"
}

# ---------------------------------------------------------------------------
# DFU helpers
# ---------------------------------------------------------------------------

UDEV_RULE_DIRS=(/run/udev/rules.d /etc/udev/rules.d)

# host_dfu_prepare : make the host safe for checkm8/Orchard. Reversible:
# rule 70 is kept on cleanup, usbmuxd stays stopped. Rule 71 must be absent.
host_dfu_prepare() {
  local dir
  for dir in "${UDEV_RULE_DIRS[@]}"; do
    if [ -e "$dir/71-orchard-unbind-mfi.rules" ]; then
      notify_fail host "rule 71 is present and breaks checkra1n: $dir/71-orchard-unbind-mfi.rules"
      notify_action host "remove it, reload udev, then retry"
      return 1
    fi
  done
  if pgrep -f '[g]aster' >/dev/null 2>&1; then
    notify_fail host "gaster is already running; stop it before DFU work"
    return 1
  fi
  if pgrep -f 'checkra1n-53154d87594cf67c[.]real' >/dev/null 2>&1; then
    notify_fail host "checkra1n is already running; stop it before DFU work"
    return 1
  fi
  host_rule_install || return 1
  host_usbmuxd_stop || return 1
  return 0
}

dfu_dir() { usb_product_dirs 1227 | head -1; }

# wait_single_product <product> <seconds> <scope> [pid] [log] [status-file]
# Waits until exactly one 05ac:<product> is present. When pid is given, its
# death is handled with a short grace so a clean launcher exit can still be
# followed by enumeration; a recorded nonzero exit fails immediately.
wait_single_product() {
  local want=$1 limit=$2 scope=$3 pid=${4:-} log=${5:-} status_file=${6:-}
  local start elapsed count next_note=10 grace i rc saw_recovery=0
  start=$(date +%s)
  while :; do
    count=$(usb_product_dirs "$want" | grep -c . || true)
    if [ "$count" -eq 1 ]; then
      notify_ok "$scope" "05ac:$want present"
      return 0
    fi
    if [ "$count" -gt 1 ]; then
      notify_fail "$scope" "multiple 05ac:$want devices ($count); disconnect all but the iPad"
      return 1
    fi
    if [ "$want" = "1014" ]; then
      if usb_has_product 12ab || usb_has_product 12a8; then
        notify_fail "$scope" "the iPad booted normal iOS (05ac:12ab/12a8), not the Linux gadget"
        notify_action "$scope" "power it off completely and re-enter DFU from off; do not retry in place"
        return 1
      fi
      # 05ac:1281 Recovery is EXPECTED and transient between iBSS/iBEC and
      # m1n1. Never fail on it; the successful boots pass through 1281.
      if [ "${saw_recovery:-0}" = "0" ] && usb_has_product 1281; then
        notify_info "$scope" "Recovery 05ac:1281 seen; normal during iBSS/iBEC/m1n1, continuing"
        saw_recovery=1
      fi
    fi
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
      grace=15
      if [ -n "$status_file" ] && [ -s "$status_file" ]; then
        rc=$(cat "$status_file" 2>/dev/null || echo unknown)
        [ "$rc" = "0" ] || grace=1
      fi
      notify_warn "$scope" "process $pid exited; waiting ${grace}s for 05ac:$want"
      for ((i = 0; i < grace; i++)); do
        count=$(usb_product_dirs "$want" | grep -c . || true)
        if [ "$count" -eq 1 ]; then
          notify_ok "$scope" "05ac:$want present"
          return 0
        fi
        sleep 1
      done
      notify_fail "$scope" "process $pid exited before 05ac:$want appeared"
      if [ -n "$log" ] && [ -f "$log" ]; then
        notify_info "$scope" "tail of $log:"
        tail -20 "$log" | sed 's/^/  /'
      fi
      return 1
    fi
    elapsed=$(($(date +%s) - start))
    if [ "$elapsed" -ge "$limit" ]; then
      notify_fail "$scope" "timeout after ${limit}s waiting for 05ac:$want"
      return 1
    fi
    if [ "$elapsed" -ge "$next_note" ]; then
      notify_info "$scope" "still waiting for 05ac:$want (${elapsed}s/${limit}s)"
      next_note=$((next_note + 15))
    fi
    sleep 1
  done
}

# pipeline_kill_tree <pid> : terminate a process and its descendants, leaf first.
pipeline_kill_tree() {
  local pid=$1 child
  for child in $(pgrep -P "$pid" 2>/dev/null); do
    pipeline_kill_tree "$child"
  done
  kill -TERM "$pid" 2>/dev/null || true
}

# pipeline_kill_children : terminate this shell's direct child tree.
pipeline_kill_children() {
  local child
  for child in $(pgrep -P $$ 2>/dev/null); do
    pipeline_kill_tree "$child"
  done
}

# wait_product_absent <product> <seconds> <scope> [note-interval]
# Waits until no 05ac:<product> remains. Used after the engine stops, when the
# gadget can outlive the host process until the iPad itself powers off.
wait_product_absent() {
  local want=$1 limit=$2 scope=$3 interval=${4:-15}
  local start elapsed next_note=$interval
  start=$(date +%s)
  while usb_has_product "$want"; do
    elapsed=$(($(date +%s) - start))
    if [ "$elapsed" -ge "$limit" ]; then
      notify_fail "$scope" "timeout after ${limit}s waiting for 05ac:$want to disappear"
      return 1
    fi
    if [ "$elapsed" -ge "$next_note" ]; then
      notify_info "$scope" "still waiting for 05ac:$want to disappear (${elapsed}s/${limit}s)"
      next_note=$((next_note + interval))
    fi
    sleep 1
  done
  return 0
}

# dfu_acquire <scope> <question> [seconds]
#   Prompt for physical DFU readiness (skippable with --yes), wait for exactly
#   one 05ac:1227, make its node writable, and record it in the checkpoint.
dfu_acquire() {
  local scope=$1 question=$2 limit=${3:-${DFU_WAIT_SECONDS:-300}}
  local count dir node serial

  if usb_has_product 1014; then
    notify_fail "$scope" "iPad is still running Linux (05ac:1014); power it off completely first"
    notify_action "$scope" "hold Power 10-15s until the screen stays black"
    return 1
  fi

  count=$(usb_product_dirs 1227 | grep -c . || true)
  if [ "$count" -gt 1 ]; then
    notify_fail "$scope" "multiple DFU devices ($count); disconnect all but the iPad"
    return 1
  fi
  if [ "$count" -eq 0 ]; then
    confirm "$question" || return 1
    notify_info "$scope" "waiting up to ${limit}s for exactly one 05ac:1227"
    wait_single_product 1227 "$limit" "$scope" || return 1
  else
    notify_ok "$scope" "05ac:1227 already present"
  fi

  dir=$(dfu_dir)
  [ -n "$dir" ] || {
    notify_fail "$scope" "DFU directory disappeared; re-enter DFU"
    return 1
  }
  node=$(usb_node_for "$dir")
  if [ ! -w "$node" ]; then
    notify_warn "$scope" "DFU node is not writable yet: $node"
    need_root || return 1
    "${SUDO[@]}" udevadm trigger --action=add --subsystem-match=usb \
      --attr-match=idVendor=05ac 2>/dev/null || true
    sleep 0.5
  fi
  if [ ! -w "$node" ]; then
    notify_fail "$scope" "DFU node is not writable: $node (rule 70 missing?)"
    notify_action "$scope" "inspect ./debug/udev.sh and fix USB access before retrying"
    return 1
  fi
  serial=$(dfu_record "$dir")
  notify_ok "$scope" "DFU: $dir serial=${serial:-unknown} node=$node"
  return 0
}

dfu_record() {
  local dir=$1 serial node
  serial=$(cat "$dir/serial" 2>/dev/null || true)
  node=$(usb_node_for "$dir")
  state_load || PSTATE=()
  state_put DFU_DIR "$dir"
  state_put DFU_SERIAL "$serial"
  state_put DFU_NODE "$node"
  state_save
  printf '%s\n' "$serial"
}

dfu_state_dir() {
  state_load || return 1
  local dir
  dir=$(state_get DFU_DIR)
  [ -n "$dir" ] && [ -d "$dir" ] && [ "$(cat "$dir/idProduct" 2>/dev/null)" = 1227 ] || return 1
  printf '%s\n' "$dir"
}

dfu_state_node() {
  state_load || return 1
  printf '%s\n' "$(state_get DFU_NODE)"
}

# ---------------------------------------------------------------------------
# Destructive gates
# ---------------------------------------------------------------------------

# ALLOW_INTERNAL must come from the operator environment on every destructive
# invocation. It is deliberately never persisted in the checkpoint.
require_allow_internal() {
  [ "${ALLOW_INTERNAL:-0}" = "1" ] && return 0
  notify_fail internal "ALLOW_INTERNAL=1 is required for wipe and install"
  notify_info internal "run: ALLOW_INTERNAL=1 ./pipeline/run.sh install"
  return 1
}

# install_preflight <scope> [running-guest]
# Run the full read-only install preflight inside the chain. "running-guest"
# accepts the Orchard disk server that serves 40-wipe's host-backed guest.
install_preflight() {
  local scope=$1 context=${2:-}
  local args=(--allow-no-device)
  if [ "${PIPELINE_SKIP_INSTALL_PREFLIGHT:-0}" = "1" ]; then
    notify_info "$scope" "install preflight skipped (PIPELINE_SKIP_INSTALL_PREFLIGHT=1; tests only)"
    return 0
  fi
  [ "$context" = "running-guest" ] && args+=(--allow-orchard-disk)
  notify_step "$scope" "running install preflight (read-only)"
  if "$ROOT/scripts/core/preflight-install.sh" "${args[@]}"; then
    notify_ok "$scope" "install preflight passed"
  else
    notify_fail "$scope" "install preflight failed; no destructive step was run"
    notify_action "$scope" "fix the FAIL lines above, then retry this stage"
    return 1
  fi
}

# confirm_erase <question> : typed confirmation, never skipped by --yes.
confirm_erase() {
  local question=$1 reply
  if [ ! -t 0 ]; then
    notify_fail erase "typed ERASE confirmation needs an interactive terminal"
    notify_info erase "PIPELINE_ASSUME_YES does not apply to ERASE"
    return 1
  fi
  notify_warn erase "$question"
  notify_warn erase "this is destructive and cannot be undone from the host"
  notify_action erase "type ERASE to continue; --yes and PIPELINE_ASSUME_YES do not bypass this"
  printf 'Type ERASE to continue: '
  read -r reply || reply=""
  if [ "$reply" != "ERASE" ]; then
    notify_fail erase "not confirmed; nothing was written"
    return 1
  fi
  notify_ok erase "confirmed by operator"
  return 0
}

# gate_set <KEY> [value=1] : persist a completion gate in the checkpoint.
gate_set() {
  local key=$1 value=${2:-1}
  state_load || PSTATE=()
  state_put "$key" "$value"
  state_save
}

gate_get() {
  state_load || return 1
  state_get "$1"
}

# gate_require <KEY> <description> : fail unless KEY=1 in the checkpoint.
gate_require() {
  local key=$1 description=$2 value
  if ! state_load; then
    notify_fail gate "no checkpoint at $STATE_FILE; $description needs a completed boot run"
    return 1
  fi
  value=$(state_get "$key")
  if [ "$value" != "1" ]; then
    notify_fail gate "$description requires $key=1 (current: ${value:-unset})"
    notify_action gate "run the preceding stage first; do not skip it with --from"
    return 1
  fi
  notify_ok gate "$description ($key=1)"
  return 0
}

# lock_file_held <path> : true when another process holds an flock on path.
lock_file_held() {
  local path=$1
  [ -e "$path" ] || return 1
  ! flock -n "$path" true 2>/dev/null
}

# ---------------------------------------------------------------------------
# Process detection
# ---------------------------------------------------------------------------

# pipeline_busy_processes : every process that would compete with this
# pipeline (Orchard launcher/installer, boot engine, installer, restorer).
pipeline_busy_processes() {
  local pid rest p ancestors=" "
  p=$$
  while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do
    ancestors+="$p "
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done
  while read -r pid rest; do
    case "$ancestors" in
      *" $pid "*) continue ;;
    esac
    printf '%s %s\n' "$pid" "$rest"
  done < <(pgrep -af \
    '(^|/)(orchard|orchard-patched|orchard-disklog|orchard-stable\.sh)[[:space:]]+(launch|install)([[:space:]]|$)|proot .*orchard|(^|/)boot-ipad\.sh([[:space:]]|$)|(^|/)ibss-install[^[:space:]]*\.sh([[:space:]]|$)|(^|/)idevicerestore([[:space:]]|$)|(^|/)pipeline/engine/boot-engine(\.sh)?([[:space:]]|$)' \
    2>/dev/null)
}

orchard_launchers() {
  pgrep -af '[o]rchard[^[:space:]]*[[:space:]]+launch([[:space:]]|$)' 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# Boot engine record (pipeline/engine/boot-engine.sh)
# ---------------------------------------------------------------------------

proc_start_ticks() {
  local pid=$1 stat
  stat=$(cat "/proc/$pid/stat" 2>/dev/null) || return 1
  stat=${stat##*) }
  # After pid + comm, field 20 is the original starttime (field 22).
  set -- $stat
  printf '%s\n' "${20:-}"
}

engine_record() {
  local pid=$1 log=$2 start now
  start=$(proc_start_ticks "$pid" 2>/dev/null || true)
  now=$(date +%s)
  state_load || PSTATE=()
  state_put ENGINE_PID "$pid"
  state_put ENGINE_START "$start"
  state_put ENGINE_LOG "$log"
  state_put ENGINE_SINCE "$now"
  state_save
}

engine_clear() {
  state_load || PSTATE=()
  state_put ENGINE_PID ""
  state_put ENGINE_START ""
  state_put ENGINE_LOG ""
  state_put ENGINE_SINCE ""
  state_save
}

engine_is_ours() {
  state_load || return 1
  local pid start now
  pid=$(state_get ENGINE_PID)
  start=$(state_get ENGINE_START)
  [ -n "$pid" ] && [ -n "$start" ] || return 1
  [ -d "/proc/$pid" ] || return 1
  now=$(proc_start_ticks "$pid" 2>/dev/null || true)
  [ "$now" = "$start" ]
}

# engine_stop : stop only the engine this pipeline recorded. TERM first so the
# engine can restore drivers_autoprobe, then KILL after a grace period.
engine_stop() {
  local pid pgid i
  state_load || return 0
  pid=$(state_get ENGINE_PID)
  [ -n "$pid" ] || return 0
  if ! engine_is_ours; then
    notify_warn pipeline "recorded engine pid $pid is gone or was reused; not killing it"
    engine_clear
    return 0
  fi
  notify_info pipeline "stopping pipeline boot engine pid=$pid"
  pgid=$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')
  if [ -n "$pgid" ] && [ "$pgid" = "$pid" ]; then
    kill -TERM -- "-$pgid" 2>/dev/null || true
  else
    kill -TERM "$pid" 2>/dev/null || true
  fi
  for i in $(seq 1 100); do
    [ -d "/proc/$pid" ] || break
    sleep 0.1
  done
  if [ -d "/proc/$pid" ]; then
    notify_warn pipeline "engine did not stop on TERM; sending KILL"
    if [ -n "$pgid" ] && [ "$pgid" = "$pid" ]; then
      kill -KILL -- "-$pgid" 2>/dev/null || true
    fi
    kill -KILL "$pid" 2>/dev/null || true
  fi
  engine_clear
  return 0
}
