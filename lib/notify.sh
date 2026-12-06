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
# Section: blank line, then a rule fitted to the width.
#
# Width: NOTIFY_WIDTH, else COLUMNS, else the terminal's columns, else 100.
# Long messages wrap under the message column on a terminal; plain (piped or
# redirected) output keeps exactly one event per line so logs stay grep-able.
# CR, tabs and leaked CSI sequences from a child TUI are stripped.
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

  # Width used for wrapping: NOTIFY_WIDTH, then COLUMNS, then the terminal.
  # Wrapping only happens in colour mode (a terminal); plain log files keep
  # one event per line so grep and diffs stay exact.
  _notify_width() {
    local w=${NOTIFY_WIDTH:-}
    if [ -z "$w" ]; then
      w=${COLUMNS:-}
      [ -n "$w" ] || w=$(tput cols 2>/dev/null || true)
    fi
    case "$w" in ''|*[!0-9]*) w=100 ;; esac
    [ "$w" -lt 40 ] && w=40
    printf '%s' "$w"
  }

  # Strip CR, tabs and stray escape sequences a child TUI may have left in a
  # line before it reaches notify.
  _notify_clean() {
    local text=$1
    case "$text" in
      *$'\r'*|*$'\t'*|*$'\033'*)
        printf '%s' "$text" | tr -d '\r' | tr '\t' ' ' |
          sed -e 's/\x1b\[[0-9;?]*[@-~]//g' -e 's/\x1b[()][A-Za-z0-9]//g'
        ;;
      *) printf '%s' "$text" ;;
    esac
  }

  # Print a message wrapped to <width> with continuation lines aligned under
  # the message column, one word-separated line per paragraph. When $4 names
  # an SGR prefix, every physical line is coloured with it.
  _notify_body() {
    local text=$1 width=$2 indent=$3 sgr=${4:-} line word out len
    while IFS= read -r line; do
      [ -n "$line" ] || { printf '\n'; continue; }
      out=""
      len=0
      for word in $line; do
        if [ "${#word}" -gt "$width" ]; then
          # A single token longer than the width (a path, a URL): hard-split
          # it so the line still fits.
          [ -n "$out" ] && printf '%s%s\033[0m\n' "$sgr" "$out"
          while [ "${#word}" -gt "$width" ]; do
            printf '%s%s%s\033[0m\n' "$sgr" "$indent" "${word:0:width}"
            word=${word:width}
          done
          out=$indent$word
          len=${#word}
          continue
        fi
        if [ -z "$out" ]; then
          out=$word
          len=${#word}
        elif [ $(( len + 1 + ${#word} )) -le "$width" ]; then
          out="$out $word"
          len=$(( len + 1 + ${#word} ))
        else
          printf '%s%s\033[0m\n' "$sgr" "$out"
          out=$indent$word
          len=${#word}
        fi
      done
      printf '%s%s\033[0m\n' "$sgr" "$out"
    done <<< "$text"
  }

  _notify() {
    local level=$1
    local scope=$2
    shift 2
    local icon code msg prefix pad sgr
    icon=$(_notify_icon "$level")
    msg=$(_notify_clean "$*")
    # Display width of "HH:MM:SS X LEVEL [scope] " (21 + scope).
    prefix=$((21 + ${#scope}))
    # Operator actions start a visually separate block: one blank line when
    # the level changes, and a badge/colour that no other level uses.
    if [ "$level" = ACTION ] && [ "${_NOTIFY_LAST_LEVEL:-}" != ACTION ]; then
      printf '\n'
    fi
    _NOTIFY_LAST_LEVEL=$level
    if _notify_color_enabled; then
      # Clear whatever a leaked TUI fragment left on this line (only when
      # printing straight to a terminal; the tee'd log stays CR-free).
      [ -t 1 ] && printf '\r\033[K'
      if [ "$level" = ACTION ]; then
        printf '%s \033[1;30;46m▶ ACTION\033[0m \033[1;36m[%s]\033[0m ' \
          "$(notify_ts)" "$scope"
        pad=$(printf '%*s' "$prefix" '')
        _notify_body "$msg" "$(( $(_notify_width) - prefix ))" "$pad" $'\033[1;36m'
        return
      fi
      code=$(_notify_color "$level")
      printf '%s %s%s %-6s\033[0m [%s] ' \
        "$(notify_ts)" "$code" "$icon" "$level" "$scope"
      pad=$(printf '%*s' "$prefix" '')
      _notify_body "$msg" "$(( $(_notify_width) - prefix ))" "$pad"
    else
      # Plain text (logs): same columns as every other level; ACTION keeps
      # its leading blank line and gets a `!` gutter so it never hides.
      if [ "$level" = ACTION ]; then
        printf '%s %s %-6s [%s] %s\n' \
          "$(notify_ts)" '!' "$level" "$scope" "$msg"
      else
        printf '%s %s %-6s [%s] %s\n' \
          "$(notify_ts)" "$icon" "$level" "$scope" "$msg"
      fi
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

  # notify_section <title...> : blank line + rule fitted to the terminal width
  notify_section() {
    local title="$*" width rule fill
    width=$(_notify_width)
    rule=$(( width - 4 - ${#title} ))
    [ "$rule" -lt 4 ] && rule=4
    printf -v fill '%*s' "$rule" ''
    if _notify_color_enabled; then
      # ${fill// /─} edits a character, not a byte, so the box line stays
      # valid UTF-8 (tr with a multibyte replacement would not).
      fill=${fill// /─}
      printf '\n\033[1;35m── %s %s\033[0m\n' "$title" "$fill"
    else
      fill=${fill// /-}
      printf '\n── %s %s\n' "$title" "$fill"
    fi
  }
fi
