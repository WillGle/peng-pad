#!/usr/bin/env bash
# Continuous watchdog for the iPad A7 Linux install.
# Logs mode transitions, prompts for Trust/DFU when the iPad is in iOS/recovery,
# and starts the full-reset installer once the iPad is in DFU.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
if [[ -f /etc/udev/rules.d/70-orchard-installer.rules ]]; then
  export PATH="$HOME/.local/bin:$PATH"
else
  export PATH="$ROOT/scripts/bin:$HOME/.local/bin:$PATH"
fi
STATE="$ROOT/state"
LOG="$ROOT/logs/watchdog.log"
mkdir -p "$STATE" "$ROOT/logs"
exec 9>"$STATE/watchdog.lock"
if ! flock -n 9; then
  echo "watchdog already running" >&2
  exit 0
fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

ipad_tsv() {
  local json
  json=$(orchard devices --json 2>/dev/null || echo '{"devices":[]}')
  jq -r '
    .devices[]
    | select(((.product // "") | test("iPad"; "i"))
          or ((.board // "") | test("^j(71|72|73|85|86|87)$")))
    | [.mode, (.location // "-"), (.product // "-"), (.board // "-"), (.ecid // "-")]
    | @tsv
  ' <<<"$json" 2>/dev/null | head -1
}

log "watchdog started (pid $$)"
last_mode=""
last_prompt=-120
dfu_attempted=0

while true; do
  line=$(ipad_tsv)
  if [[ -z "$line" ]]; then
    mode=none; loc=-; product=-; board=-; ecid=-
  else
    IFS=$'\t' read -r mode loc product board ecid <<<"$line"
  fi

  if [[ "$mode" != "$last_mode" ]]; then
    log "mode=$mode product=$product board=$board ecid=$ecid"
    last_mode=$mode
  fi

  case "$mode" in
    dfu)
      if [[ ! -f "$STATE/installed" && "$dfu_attempted" -eq 0 ]]; then
        dfu_attempted=1
        log "DFU detected: starting full-reset install"
        if "$ROOT/scripts/legacy/install-full-reset.sh" --yes >>"$LOG" 2>&1; then
          log "install script finished"
        else
          log "install script failed; not retrying until the iPad leaves and re-enters DFU"
        fi
      fi
      ;;
    normal|recovery)
      dfu_attempted=0
      if (( SECONDS - last_prompt >= 120 )); then
        last_prompt=$SECONDS
        log "mode=$mode: running orchard dfu enter (unlock + Trust, then DFU buttons)"
        timeout 240 "$ROOT/scripts/bin/orchard" dfu enter --wait 0 >>"$LOG" 2>&1 \
          || log "dfu enter returned $?; will retry in 120s"
      fi
      ;;
    linux)
      dfu_attempted=0
      if [[ ! -f "$STATE/installed" ]]; then
        touch "$STATE/installed"
        log "Linux detected: install is running"
      fi
      ;;
    pongo|m1n1)
      dfu_attempted=0
      ;;
    none)
      dfu_attempted=0
      ;;
  esac

  sleep 3
done
