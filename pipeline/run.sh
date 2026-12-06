#!/usr/bin/env bash
# Single operator entry point for boot and internal install.
#
#   ./pipeline/run.sh --list                 list both workflows and gates
#   ./pipeline/run.sh --status               stage marks, checkpoint, lock, engine
#   ./pipeline/run.sh                        boot: resume at the checkpoint
#   ./pipeline/run.sh --from 10-dfu          boot: force a stage onward
#   ./pipeline/run.sh --until 30-guest-verify
#   ./pipeline/run.sh install                install: requires BOOT_OK=1, MODE=disk
#   ./pipeline/run.sh install --from 40-wipe
#   ./pipeline/run.sh --cleanup              stop our engine and restore host state
#   ./pipeline/run.sh --cleanup-mfi          restore autoprobe/MFi block only
#
# Modes and profile:
#   --mode reference|disk    reference = installed Orchard system (default)
#   --image PATH             implies --mode disk; defaults to the verified v3 image
#   --profile baseline|minimal
#   --yes                    auto-confirm physical-readiness prompts only
#
# Destructive install stages additionally need ALLOW_INTERNAL=1 in the
# environment and a typed ERASE. PIPELINE_ASSUME_YES/--yes never skips ERASE.
#
# Config is fixed for a run. Changing mode/image/profile needs --new-run.
# There is exactly one checkpoint: state/pipeline-state.env.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"
cd "$ROOT" || exit 2

# run_stage pipes each stage through tee, so the stage itself cannot see a TTY.
# Propagate the operator's terminal choice to keep the icon/colour style.
if [ -z "${NOTIFY_COLOR:-}" ] && [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  NOTIFY_COLOR=always
fi
[ -n "${NOTIFY_COLOR:-}" ] && export NOTIFY_COLOR

usage() {
  sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
}

fail() {
  notify_fail pipeline "$*"
  exit 2
}

LOCK_HELD=0
acquire_lock() {
  mkdir -p "$STATE_DIR" || fail "cannot create $STATE_DIR"
  exec 9>"$LOCK_FILE" || fail "cannot open $LOCK_FILE"
  if ! flock -n 9; then
    notify_fail pipeline "another pipeline run holds $LOCK_FILE"
    notify_info pipeline "inspect (read-only): ./debug/processes.sh ; ./debug/state.sh"
    exit 1
  fi
  LOCK_HELD=1
  export PIPELINE_LOCK_HELD=1
}

lock_state() {
  if [ ! -e "$LOCK_FILE" ]; then
    printf 'FREE'
    return 0
  fi
  if flock -n "$LOCK_FILE" true 2>/dev/null; then
    printf 'FREE'
  else
    printf 'HELD'
  fi
}

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------

WORKFLOW=""
WORKFLOW_EXPLICIT=0
LIST=0
STATUS=0
LIST_WORKFLOW=""
NEW_RUN=0
CLEANUP=""
FROM=""
UNTIL=""
CLI_MODE=""
CLI_IMAGE=""
CLI_PROFILE=""
ENV_MODE=${MODE:-}
ENV_IMAGE=${IMAGE:-}
ENV_PROFILE=${PROFILE:-}

while [ $# -gt 0 ]; do
  case "$1" in
    boot|install)
      [ -z "$WORKFLOW" ] || fail "workflow already selected: $WORKFLOW"
      WORKFLOW=$1
      WORKFLOW_EXPLICIT=1
      ;;
    --list)
      LIST=1
      if [ $# -ge 2 ]; then
        case "$2" in
          boot|install|all) LIST_WORKFLOW=$2; shift ;;
        esac
      fi
      ;;
    --status) STATUS=1 ;;
    --new-run) NEW_RUN=1 ;;
    --cleanup) CLEANUP=full ;;
    --cleanup-mfi) CLEANUP=mfi ;;
    --from)
      [ $# -ge 2 ] || fail "--from needs a stage name"
      FROM=$2
      shift
      ;;
    --until)
      [ $# -ge 2 ] || fail "--until needs a stage name"
      UNTIL=$2
      shift
      ;;
    --mode)
      [ $# -ge 2 ] || fail "--mode needs reference or disk"
      CLI_MODE=$2
      shift
      ;;
    --image)
      [ $# -ge 2 ] || fail "--image needs a path"
      CLI_IMAGE=$2
      CLI_MODE=disk
      shift
      ;;
    --profile)
      [ $# -ge 2 ] || fail "--profile needs baseline or minimal"
      CLI_PROFILE=$2
      shift
      ;;
    --baseline) CLI_PROFILE=baseline ;;
    --minimal) CLI_PROFILE=minimal ;;
    --yes) export PIPELINE_ASSUME_YES=1 ;;
    -h|--help|help)
      usage
      exit 0
      ;;
    *)
      fail "unknown argument: $1 (see --help)"
      ;;
  esac
  shift
done

case "$CLI_MODE" in
  ''|reference|disk) ;;
  *) fail "unknown mode: $CLI_MODE (use reference or disk)" ;;
esac
case "$CLI_PROFILE" in
  ''|baseline|minimal) ;;
  *) fail "unknown profile: $CLI_PROFILE (use baseline or minimal)" ;;
esac

WORKFLOW=${WORKFLOW:-boot}

# `./pipeline/run.sh install --list` is a shortcut for `--list install`.
if [ -z "$LIST_WORKFLOW" ] && [ "$WORKFLOW_EXPLICIT" = 1 ]; then
  LIST_WORKFLOW=$WORKFLOW
fi

# ---------------------------------------------------------------------------
# Read-only list/status. Never takes the lock, never writes state or logs.
# ---------------------------------------------------------------------------

show_status() {
  local detailed=${1:-0} filter=$2 i mark workflow shown
  local -A seen=()
  notify_section "pipeline stages${filter:+ ($filter)}"
  for i in "${!PIPELINE_STAGES[@]}"; do
    workflow=${PIPELINE_WORKFLOWS[$i]}
    [ -n "$filter" ] && [ "$filter" != "all" ] && [ "$workflow" != "$filter" ] && continue
    if [ -z "${seen[$workflow]:-}" ]; then
      printf '\n  -- %s workflow --\n' "$workflow"
      seen[$workflow]=1
    fi
    mark=$(checkpoint_mark "${PIPELINE_STAGES[$i]}" "$i")
    printf '  [%-7s] %-18s %s\n' "$mark" "${PIPELINE_STAGES[$i]}" "${PIPELINE_RESPONSIBILITIES[$i]}"
    if [ "$detailed" = 1 ]; then
      printf '  %-9s script=pipeline/stages/%s debug=%s\n' '' "${PIPELINE_SCRIPTS[$i]}" "${PIPELINE_DEBUG[$i]}"
    fi
  done
  echo
  notify_info pipeline "version: $(date -Is)  root: $ROOT"
  notify_info pipeline "manifest: $MANIFEST (${#PIPELINE_STAGES[@]} stages)"
  notify_info pipeline "lock: $(lock_state) ($LOCK_FILE)"

  if checkpoint_load; then
    notify_info pipeline "checkpoint: $CP_STAGE (index $CP_INDEX) status=$CP_STATUS workflow=${CP_WORKFLOW:-?}"
    notify_info pipeline "config: mode=${CP_MODE:-?} profile=${CP_PROFILE:-?} image=${CP_IMAGE:-none}"
    notify_info pipeline "updated: ${CP_UPDATED:-unknown}"
    notify_info pipeline "note: ${CP_NOTE:-none}"
    [ -n "$CP_LOG" ] && notify_info pipeline "log: $CP_LOG"
    local gate line="gates:"
    for gate in BOOT_OK WIPE_OK POWEROFF_OK DFU2_OK INSTALL_OK INSTALLED_BOOT_OK VERIFY_OK; do
      if [ "$(state_get "$gate")" = "1" ]; then
        line="$line $gate"
      fi
    done
    [ "$line" = "gates:" ] && line="gates: none"
    notify_info pipeline "$line"
  else
    notify_warn pipeline "no checkpoint yet; state file is $STATE_FILE"
    notify_info pipeline "gates: none"
  fi

  if engine_is_ours; then
    local pid log
    pid=$(state_get ENGINE_PID)
    log=$(state_get ENGINE_LOG)
    notify_info engine "alive pid=$pid log=${log:-none}"
  elif [ -n "$(state_get ENGINE_PID)" ]; then
    notify_warn engine "recorded engine pid=$(state_get ENGINE_PID) is stale"
  else
    notify_info engine "no pipeline boot engine recorded"
  fi

  local running
  running=$(pipeline_busy_processes)
  if [ -n "$running" ]; then
    notify_info processes "pipeline-relevant processes:"
    printf '%s\n' "$running" | sed 's/^/  /'
  else
    notify_info processes "no Orchard/installer/restore process running"
  fi

  if host_load; then
    notify_info host "autoprobe_saved=${H_AUTOPROBE_SAVED:-none} mfi_block=$H_MFI_BLOCK mfi_was_loaded=$H_MFI_WAS_LOADED"
    notify_info host "rule70=$H_RULE_INSTALLED usbmuxd_stopped=$H_USBMUXD_STOPPED updated=${H_UPDATED:-unknown}"
  else
    notify_info host "no pipeline host changes recorded"
  fi

  if [ "$detailed" = 1 ] && checkpoint_load && [ -n "$CP_LOG" ] && [ -f "$CP_LOG" ]; then
    notify_info logs "tail of $CP_LOG:"
    tail -20 "$CP_LOG" | sed 's/^/  /'
  fi
}

if [ "$LIST" = 1 ] || [ "$STATUS" = 1 ]; then
  show_status "$STATUS" "$LIST_WORKFLOW"
  exit 0
fi

# ---------------------------------------------------------------------------
# Cleanup (takes the same lock; never touches the checkpoint)
# ---------------------------------------------------------------------------

if [ -n "$CLEANUP" ]; then
  acquire_lock
  history_append "cleanup-start" "$CLEANUP"
  engine_stop
  if ! host_cleanup "$CLEANUP"; then
    notify_fail pipeline "host cleanup failed"
    exit 1
  fi
  local_running=$(pipeline_busy_processes)
  if [ -n "$local_running" ]; then
    notify_warn pipeline "processes not owned by this pipeline are still running:"
    printf '%s\n' "$local_running" | sed 's/^/  /'
    notify_info pipeline "stop them yourself only after checking what they are"
  fi
  if [ "$CLEANUP" = full ]; then
    notify_ok pipeline "pipeline engine stopped; reversible host changes restored"
  else
    notify_ok pipeline "MFI block and drivers_autoprobe restored"
  fi
  if usb_has_product 1014; then
    notify_warn pipeline "iPad still enumerates 05ac:1014; the host no longer serves its disk"
    notify_action pipeline "hold Power 10-15s to force it off before DFU/retry"
  fi
  notify_info pipeline "usbmuxd is left stopped intentionally; rule 70 is kept"
  history_append "cleanup-ok" "$CLEANUP"
  exit 0
fi

# ---------------------------------------------------------------------------
# Validate the requested stage range against the selected workflow
# ---------------------------------------------------------------------------

FIRST_INDEX=$(workflow_first_index "$WORKFLOW")
LAST_INDEX=$(workflow_last_index "$WORKFLOW")
[ -n "$FIRST_INDEX" ] || fail "workflow '$WORKFLOW' has no stages in $MANIFEST"

FROM_INDEX=""
UNTIL_INDEX=""
if [ -n "$FROM" ]; then
  FROM_INDEX=$(stage_index "$FROM") || fail "unknown or ambiguous stage: $FROM"
  [ "$(stage_workflow_at "$FROM_INDEX")" = "$WORKFLOW" ] ||
    fail "stage $FROM belongs to the $(stage_workflow_at "$FROM_INDEX") workflow, not $WORKFLOW"
fi
if [ -n "$UNTIL" ]; then
  UNTIL_INDEX=$(stage_index "$UNTIL") || fail "unknown or ambiguous stage: $UNTIL"
  [ "$(stage_workflow_at "$UNTIL_INDEX")" = "$WORKFLOW" ] ||
    fail "stage $UNTIL belongs to the $(stage_workflow_at "$UNTIL_INDEX") workflow, not $WORKFLOW"
fi

if [ "$NEW_RUN" = 1 ]; then
  [ "$WORKFLOW" = "boot" ] || fail "install cannot start a new run; it continues the boot checkpoint"
  if [ -n "$FROM_INDEX" ] && [ "$FROM_INDEX" -gt "$FIRST_INDEX" ]; then
    fail "--new-run starts at $(stage_name_at "$FIRST_INDEX") and cannot be combined with a later --from"
  fi
fi

# ---------------------------------------------------------------------------
# Lock, then resolve mode/profile/image from the single checkpoint
# ---------------------------------------------------------------------------

acquire_lock

HAS_CHECKPOINT=0
if checkpoint_load; then
  HAS_CHECKPOINT=1
fi

PIPELINE_WORKFLOW=$WORKFLOW
export PIPELINE_WORKFLOW

if [ "$WORKFLOW" = "install" ]; then
  [ "$HAS_CHECKPOINT" = 1 ] || fail "install needs a completed boot checkpoint (BOOT_OK=1) in $STATE_FILE"
  MODE=${CP_MODE:-}
  PROFILE=${CP_PROFILE:-baseline}
  IMAGE=${CP_IMAGE:-}
  [ -n "$MODE" ] || fail "install checkpoint has no mode; finish the boot workflow first"
  [ "$MODE" = "disk" ] || fail "install requires MODE=disk (current checkpoint mode=$MODE)"
  [ -z "$CLI_MODE" ] || [ "$CLI_MODE" = "$MODE" ] ||
    fail "run is fixed to mode=$MODE; install cannot change it"
  [ -z "$CLI_PROFILE" ] || [ "$CLI_PROFILE" = "$PROFILE" ] ||
    fail "run is fixed to profile=$PROFILE; install cannot change it"
  [ -z "$CLI_IMAGE" ] || fail "install uses the image from the boot checkpoint: $IMAGE"
  [ -n "$IMAGE" ] || fail "install checkpoint has no disk image"
  [ -f "$IMAGE" ] || fail "checkpoint disk image is missing: $IMAGE"
  case "$PROFILE" in baseline|minimal) ;; *) fail "invalid checkpoint profile: $PROFILE" ;; esac
else
  if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ]; then
    if [ -n "$CP_STAGE" ] && [ "$(stage_workflow_at "$(stage_index "$CP_STAGE" 2>/dev/null || echo "$FIRST_INDEX")")" = "install" ] &&
       [ -z "$FROM_INDEX" ]; then
      fail "checkpoint belongs to the install workflow ($CP_STAGE); use --from $(stage_name_at "$FIRST_INDEX") to run the boot chain again"
    fi
    MODE=${CP_MODE:-reference}
    PROFILE=${CP_PROFILE:-baseline}
    IMAGE=${CP_IMAGE:-}
  else
    MODE=${ENV_MODE:-reference}
    PROFILE=${ENV_PROFILE:-baseline}
    IMAGE=${ENV_IMAGE:-}
  fi

  if [ -n "$CLI_MODE" ]; then
    if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ] && [ "$CLI_MODE" != "$MODE" ]; then
      fail "run is fixed to mode=$MODE; use --new-run to change it"
    fi
    MODE=$CLI_MODE
  fi
  if [ -n "$CLI_PROFILE" ]; then
    if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ] && [ "$CLI_PROFILE" != "$PROFILE" ]; then
      fail "run is fixed to profile=$PROFILE; use --new-run to change it"
    fi
    PROFILE=$CLI_PROFILE
  fi

  case "$MODE" in
    reference)
      [ -z "$CLI_IMAGE" ] || fail "--image implies disk mode; pass --mode disk as well"
      IMAGE=""
      ;;
    disk)
      [ -n "$CLI_IMAGE" ] && IMAGE=$CLI_IMAGE
      [ -n "$IMAGE" ] || IMAGE=$(image_default)
      IMAGE=$(realpath -m -- "$IMAGE")
      if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ] && [ -n "$CP_IMAGE" ] && [ "$IMAGE" != "$CP_IMAGE" ]; then
        fail "run is fixed to image=$CP_IMAGE; use --new-run to change it"
      fi
      [ -f "$IMAGE" ] || fail "disk image does not exist: $IMAGE"
      ;;
    *) fail "unknown mode: $MODE (use reference or disk)" ;;
  esac
  case "$PROFILE" in
    baseline|minimal) ;;
    *) fail "unknown profile: $PROFILE (use baseline or minimal)" ;;
  esac

  # An exported MODE/IMAGE/PROFILE is an input like a CLI flag. Reject a
  # changed value instead of letting the environment override the checkpoint.
  if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ]; then
    if [ -n "$ENV_MODE" ] && [ "$ENV_MODE" != "$MODE" ]; then
      fail "run is fixed to mode=$MODE (environment asked for $ENV_MODE); use --new-run"
    fi
    if [ -n "$ENV_PROFILE" ] && [ "$ENV_PROFILE" != "$PROFILE" ]; then
      fail "run is fixed to profile=$PROFILE (environment asked for $ENV_PROFILE); use --new-run"
    fi
    if [ -n "$ENV_IMAGE" ] && [ "$ENV_IMAGE" != "$IMAGE" ]; then
      fail "run is fixed to image=${IMAGE:-none} (environment asked for $ENV_IMAGE); use --new-run"
    fi
  fi
fi

export MODE PROFILE IMAGE

# ---------------------------------------------------------------------------
# Install gate: the boot checkpoint must be OK before any install stage.
# ---------------------------------------------------------------------------

if [ "$WORKFLOW" = "install" ]; then
  if ! gate_require BOOT_OK "the install workflow"; then
    notify_info pipeline "finish the boot workflow first: ./pipeline/run.sh"
    exit 1
  fi
fi

# ---------------------------------------------------------------------------
# Start index inside the selected workflow
# ---------------------------------------------------------------------------

START=$FIRST_INDEX
RESUMED_FROM=""
if [ -n "$FROM_INDEX" ]; then
  START=$FROM_INDEX
elif [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ]; then
  if CP_INDEX=$(stage_index "$CP_STAGE"); then
    if [ "$(stage_workflow_at "$CP_INDEX")" = "$WORKFLOW" ]; then
      RESUMED_FROM=$CP_STAGE
      case "$CP_STATUS" in
        ok)
          START=$((CP_INDEX + 1))
          # Skip to the first stage of this workflow when the checkpoint is the
          # last one and the other workflow comes later in the manifest.
          if [ "$START" -le "$LAST_INDEX" ] && [ "$(stage_workflow_at "$START")" != "$WORKFLOW" ]; then
            START=$((LAST_INDEX + 1))
          fi
          ;;
        failed|running|*) START=$CP_INDEX ;;
      esac
    else
      notify_warn pipeline "checkpoint is $CP_STAGE from the $(stage_workflow_at "$CP_INDEX") workflow; starting $WORKFLOW at $(stage_name_at "$FIRST_INDEX")"
      START=$FIRST_INDEX
    fi
  else
    notify_warn pipeline "checkpoint names a stage that no longer exists ($CP_STAGE)"
    notify_info pipeline "start explicitly with --from <stage>; not guessing"
    exit 2
  fi
fi

STOP=$LAST_INDEX
[ -n "$UNTIL_INDEX" ] && STOP=$UNTIL_INDEX
if [ "$START" -gt "$STOP" ]; then
  notify_ok pipeline "$WORKFLOW workflow already complete through $(stage_name_at "$STOP"); nothing to run"
  checkpoint_show
  exit 0
fi

# ---------------------------------------------------------------------------
# Run id and checkpoint
# ---------------------------------------------------------------------------

if [ "$NEW_RUN" = 0 ] && [ "$HAS_CHECKPOINT" = 1 ] && [ -n "$CP_RUN_ID" ]; then
  PIPELINE_RUN_ID=$CP_RUN_ID
else
  PIPELINE_RUN_ID=$(date +%Y%m%d-%H%M%S)
fi
export PIPELINE_RUN_ID
PIPELINE_LOG_DIR="$PIPELINE_LOG_ROOT/$PIPELINE_RUN_ID"
export PIPELINE_LOG_DIR
pipeline_init || fail "cannot create pipeline state/log directories"

if [ "$NEW_RUN" = 1 ] || [ "$HAS_CHECKPOINT" = 0 ]; then
  state_reset_run
fi
state_load || PSTATE=()
state_put RUN_ID "$PIPELINE_RUN_ID"
state_put WORKFLOW "$WORKFLOW"
state_put MODE "$MODE"
state_put IMAGE "$IMAGE"
state_put PROFILE "$PROFILE"
state_save

i=$START
mark_interrupted() {
  local stage index
  stage=${PIPELINE_STAGES[$i]:-$(state_get STAGE)}
  index=${i:-$(state_get INDEX)}
  checkpoint_write "$stage" "$index" failed "interrupted" "$(state_get LOG)"
}
trap 'notify_warn pipeline "interrupted"; pipeline_kill_children; mark_interrupted; history_append "run-interrupted" "stage=${PIPELINE_STAGES[$i]:-?}"; exit 130' INT TERM

notify_section "$WORKFLOW run $PIPELINE_RUN_ID"
[ -n "$RESUMED_FROM" ] && notify_info pipeline "resume checkpoint: $RESUMED_FROM (status ${CP_STATUS:-unknown})"
notify_info pipeline "config: mode=$MODE profile=$PROFILE image=${IMAGE:-none}"
notify_info pipeline "run: $(stage_name_at "$START") .. $(stage_name_at "$STOP")"
notify_info pipeline "run dir: $PIPELINE_LOG_DIR"
notify_info pipeline "lock: $LOCK_FILE"
checkpoint_show
history_append "run-start" "workflow=$WORKFLOW mode=$MODE profile=$PROFILE image=${IMAGE:-none} from=$(stage_name_at "$START") until=$(stage_name_at "$STOP")"

rc=0
for ((i = START; i <= STOP; i++)); do
  stage=${PIPELINE_STAGES[$i]}
  script="$HERE/stages/$(stage_script_at "$i")"
  if [ ! -f "$script" ]; then
    notify_fail pipeline "stage script missing: $script"
    rc=2
    break
  fi
  export PIPELINE_STAGE_INDEX=$i
  export PIPELINE_STAGE_NAME=$stage
  if run_stage "$stage" "$i" bash "$script"; then
    :
  else
    rc=$?
    break
  fi
done

checkpoint_show
if [ "$rc" -ne 0 ]; then
  notify_fail pipeline "chain stopped at ${PIPELINE_STAGES[$i]} (exit $rc)"
  notify_action pipeline "change one variable, then retry: ./pipeline/run.sh --from ${PIPELINE_STAGES[$i]}"
  notify_info pipeline "host changes and the engine are kept for inspection"
  notify_info pipeline "read-only triage: ./debug/all.sh"
  notify_action pipeline "to stop the engine and restore host state: ./pipeline/run.sh --cleanup"
  history_append "run-failed" "stage=${PIPELINE_STAGES[$i]} exit=$rc"
  exit "$rc"
fi
if [ -n "$UNTIL_INDEX" ] && [ "$i" -gt "$UNTIL_INDEX" ]; then
  notify_ok pipeline "stopped after $(stage_name_at "$UNTIL_INDEX") (--until)"
  history_append "run-partial" "until=$(stage_name_at "$UNTIL_INDEX")"
else
  notify_ok pipeline "$WORKFLOW workflow complete"
  history_append "run-ok" "workflow=$WORKFLOW"
fi
exit 0
