#!/usr/bin/env bash
# Shared notification style for every pipeline, install and debug script.
#
# Format:  HH:MM:SS ICON LEVEL [scope] message
# Levels:  ACTION STEP INFO OK WARN FAIL DEBUG
#
# Convention:
#   ACTION = the operator must do something now (physical step or command)
#   STEP   = the script is doing work automatically
#   INFO   = context/state; no operator action required
#   WARN   = abnormal/risky state
#   OK/FAIL/DEBUG = result and diagnostics
#
# Colour: NOTIFY_COLOR=auto (default), always, or never.  auto colours only
# when stdout is a terminal.  NO_COLOR=1 disables it.  run.sh exports
# NOTIFY_COLOR=always when its own stdout is a terminal, so stage logs printed
# through tee also get the visual level/icon; messages stay plain text.
#
# Section: blank line, then a rule with the title.
#
# Source this file; do not execute it. It must not change the caller's shell
# options, working directory or variables other than NOTIFY_LIB_LOADED.

if [ "${NOTIFY_LIB_LOADED:-0}" != "1" ]; then
  NOTIFY_LIB_LOADED=1

  notify_ts() {
    date +%H:%M:%S
  }

  _notify_color_enabled() {
    case "${NOTIFY_COLOR:-auto}" in
      always|1|yes) return 0 ;;
      never|0|no) return 1 ;;
    esac
    [ -t 1 ] || return 1
    [ "${TERM:-dumb}" != "dumb" ] || return 1
    [ -z "${NO_COLOR:-}" ] || return 1
    return 0
  }

  _notify_color() {
    case "$1" in
      ACTION) printf '\033[1;36m' ;;
      STEP)   printf '\033[1;34m' ;;
      INFO)   printf '\033[2;37m' ;;
      OK)     printf '\033[1;32m' ;;
      WARN)   printf '\033[1;33m' ;;
      FAIL)   printf '\033[1;31m' ;;
      DEBUG)  printf '\033[2;35m' ;;
      *)      printf '' ;;
    esac
  }

  _notify_icon() {
    case "$1" in
      ACTION) printf '➜' ;;
      STEP)   printf '•' ;;
      INFO)   printf 'ℹ' ;;
      OK)     printf '✓' ;;
      WARN)   printf '!' ;;
      FAIL)   printf '✗' ;;
      DEBUG)  printf '·' ;;
      *)      printf ' ' ;;
    esac
  }

  _notify() {
    local level=$1
    local scope=$2
    shift 2
    local icon code
    icon=$(_notify_icon "$level")
    if _notify_color_enabled; then
      code=$(_notify_color "$level")
      printf '%s %s%s %-6s\033[0m [%s] %s\n' \
        "$(notify_ts)" "$code" "$icon" "$level" "$scope" "$*"
    else
      printf '%s %s %-6s [%s] %s\n' \
        "$(notify_ts)" "$icon" "$level" "$scope" "$*"
    fi
  }

  # notify_action <scope> <message...> : operator must act now
  notify_action() { _notify ACTION "$@"; }
  # notify_step <scope> <message...>
  notify_step() { _notify STEP "$@"; }
  # notify_info <scope> <message...>
  notify_info() { _notify INFO "$@"; }
  # notify_ok <scope> <message...>
  notify_ok() { _notify OK "$@"; }
  # notify_warn <scope> <message...>
  notify_warn() { _notify WARN "$@"; }
  # notify_fail <scope> <message...>
  notify_fail() { _notify FAIL "$@"; }
  # notify_debug <scope> <message...>
  notify_debug() { _notify DEBUG "$@"; }

  # notify_die <scope> <message...> : print FAIL and exit 1.
  notify_die() {
    notify_fail "$@"
    exit 1
  }

  # notify_section <title...> : blank line + visual rule
  notify_section() {
    local title="$*"
    if _notify_color_enabled; then
      printf '\n\033[1;35m── %s ─────────────────────────────────\033[0m\n' "$title"
    else
      printf '\n── %s ─────────────────────────────────\n' "$title"
    fi
  }
fi
