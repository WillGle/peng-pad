#!/usr/bin/env bash
# Keep pipeline housekeeping off the exploit tool's CPU core.
#
# Orchard's --busy-cpu puts gaster on the last CPU core it may use (core 15
# on this 16-core host) and keeps every other core spinning. A watcher, tail,
# countdown helper or poll loop scheduled on gaster's core can preempt it
# during the short PATCH window, so pin those helpers to a housekeeping core
# instead. Never pin the engine or anything that launches Orchard: the tool
# inherits the engine's full affinity mask and chooses its own core from it.
#
# Source this file; do not execute it.

if [ "${CPU_LIB_LOADED:-0}" != "1" ]; then
  CPU_LIB_LOADED=1

  # cpu_housekeeping_available : true when taskset and at least two CPUs exist.
  cpu_housekeeping_available() {
    command -v taskset >/dev/null 2>&1 || return 1
    local cpu=${PIPELINE_HOUSEKEEPING_CPU:-0} total
    case "$cpu" in ''|*[!0-9]*) return 1 ;; esac
    total=$(getconf _NPROCESSORS_ONLN 2>/dev/null ||
      nproc 2>/dev/null || printf '1')
    case "$total" in ''|*[!0-9]*) total=1 ;; esac
    [ "$total" -ge 2 ] || return 1
    [ "$cpu" -lt "$total" ] || return 1
    return 0
  }

  # cpu_pin_self : pin the current bash process (and future children) to the
  # housekeeping CPU. BASHPID is deliberate: inside a background subshell this
  # must pin that subshell, not its parent shell.
  cpu_pin_self() {
    cpu_housekeeping_available || return 0
    taskset -pc "${PIPELINE_HOUSEKEEPING_CPU:-0}" "${BASHPID:-$$}" \
      >/dev/null 2>&1 || true
    return 0
  }

  # cpu_housekeeping <command> [args...] : run one command pinned to the
  # housekeeping CPU. Falls back to a plain exec when taskset is unavailable.
  cpu_housekeeping() {
    if cpu_housekeeping_available; then
      taskset -c "${PIPELINE_HOUSEKEEPING_CPU:-0}" "$@"
    else
      "$@"
    fi
  }
fi
