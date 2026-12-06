#!/usr/bin/env bash
# Safe key/value state encoding shared by the pipeline and the read-only debug
# tools. Never source or eval a state file.
#
# Format: one KEY=value per line. Keys are [A-Z][A-Z0-9_]*. The pipeline writes
# values with state_encode (backslash/newline/tab/CR escaped, no shell
# metacharacters interpreted). For compatibility with older state written with
# printf %q, the loader also understands single-quoted, double-quoted and $'...'
# values through state_unquote(). Neither decoder executes input.
#
# Source this file; do not execute it.

# state_encode <string> : print the on-disk form (no trailing newline).
state_encode() {
  local s=$1 out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    case "$c" in
      '\') out+='\\' ;;
      $'\n') out+='\n' ;;
      $'\t') out+='\t' ;;
      $'\r') out+='\r' ;;
      *) out+=$c ;;
    esac
  done
  printf '%s' "$out"
}

# state_decode <string> : decode the pipeline's on-disk form.
state_decode() {
  local s=$1 out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    if [ "$c" != '\' ]; then
      out+=$c
      continue
    fi
    i=$((i + 1))
    c=${s:i:1}
    case "$c" in
      '\') out+='\' ;;
      n) out+=$'\n' ;;
      t) out+=$'\t' ;;
      r) out+=$'\r' ;;
      '') out+='\' ;;
      *) out+='\'"$c" ;;
    esac
  done
  printf '%s' "$out"
}

# state_unquote <shell-quoted-value> : decode printf %q forms without eval.
state_unquote() {
  local s=$1 out="" i=0 c inner
  if [ "${s:0:2}" = "\$'" ] && [ "${s: -1}" = "'" ]; then
    inner=${s:2:${#s}-3}
    inner=${inner//\\\'/\'}
    printf '%b' "$inner"
    return 0
  fi
  while [ "$i" -lt "${#s}" ]; do
    c=${s:i:1}
    case "$c" in
      "'")
        i=$((i + 1))
        while [ "$i" -lt "${#s}" ]; do
          c=${s:i:1}
          i=$((i + 1))
          [ "$c" = "'" ] && break
          out+=$c
        done
        ;;
      '"')
        i=$((i + 1))
        while [ "$i" -lt "${#s}" ]; do
          c=${s:i:1}
          i=$((i + 1))
          [ "$c" = '"' ] && break
          if [ "$c" = '\' ] && [ "$i" -lt "${#s}" ]; then
            c=${s:i:1}
            i=$((i + 1))
          fi
          out+=$c
        done
        ;;
      '\')
        i=$((i + 1))
        [ "$i" -lt "${#s}" ] || break
        out+=${s:i:1}
        i=$((i + 1))
        ;;
      *)
        out+=$c
        i=$((i + 1))
        ;;
    esac
  done
  printf '%s' "$out"
}

# kv_load_file <file> <assoc-array-name>
#   Parse a state file into an existing associative array. Returns 1 when the
#   file does not exist or is empty. Invalid lines are ignored, not executed.
kv_load_file() {
  local file=$1 mapname=$2 line key value
  local -n map=$mapname
  [ -s "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in
      ''|'#'*) continue ;;
      *=*) ;;
      *) continue ;;
    esac
    key=${line%%=*}
    value=${line#*=}
    [[ $key =~ ^[A-Z][A-Z0-9_]*$ ]] || continue
    if [[ $value == \$\'*\' || $value == \'*\' || $value == \"*\" ]]; then
      map[$key]=$(state_unquote "$value")
    else
      map[$key]=$(state_decode "$value")
    fi
  done <"$file"
  return 0
}

# kv_get <assoc-array-name> <key> : print a value without a trailing newline.
kv_get() {
  local mapname=$1 key=$2
  local -n map=$mapname
  printf '%s' "${map[$key]:-}"
}
