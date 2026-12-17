#!/usr/bin/env bash
# STAGE 80-boot-installed — boot the internal install and wait for SSH.
# Responsibility: detect the real post-install state. Reuse an already-booted
# installed Linux; if it is in DFU, start the reference launcher directly
# (never scripts/core/boot-ipad.sh); if the state is unknown, print the explicit
# "đưa iPad về DFU rồi tiếp tục" instruction and wait. No wipe, no install.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=installed
notify_section "stage 80-boot-installed"
gate_require INSTALL_OK "the installed-boot stage" || exit 1

booted_installed() {
  local src
  src=$(guest_root_source)
  [ "$src" = "/dev/asp0n1p2" ] || {
    notify_fail "$SCOPE" "guest root is '${src:-unknown}', not /dev/asp0n1p2"
    return 1
  }
  notify_ok "$SCOPE" "installed system is already booted (root $src)"
  gate_set INSTALLED_BOOT_OK 1
  return 0
}

# 1. A live 05ac:1014 means Linux is already running. Never start a second
#    launcher: wait for SSH, then require the internal root.
if usb_has_product 1014; then
  notify_info "$SCOPE" "05ac:1014 is already present; not launching another Orchard"
  ifc=$(net_ncm_iface 2>/dev/null || true)
  [ -n "$ifc" ] && net_ensure_ncm_ip >/dev/null 2>&1 || true
  if guest_wait "${GUEST_WAIT_SECONDS:-1800}" "$SCOPE"; then
    booted_installed || exit 1
    exit 0
  fi
  notify_fail "$SCOPE" "05ac:1014 is present but SSH never came up"
  notify_action "$SCOPE" "do not launch a second Orchard; inspect ./debug/gadget.sh and ./debug/logs.sh"
  notify_action "$SCOPE" "power the iPad off, put it in DFU, then retry ./pipeline/run.sh install --from 80-boot-installed"
  exit 1
fi

# 2. No live Linux. Require DFU, but say exactly what is unknown. The
#    post-install USB state is not verified in the lab, so do not guess.
if ! usb_has_product 1227; then
  notify_warn "$SCOPE" "post-install state is unverified: the iPad may be off, booting, or in recovery"
  notify_action "$SCOPE" "đưa iPad về DFU rồi tiếp tục"
  notify_action "$SCOPE" "do not disconnect the cable while the installer finishes"
fi
dfu_acquire "$SCOPE" \
  "Đưa iPad về DFU rồi tiếp tục: power off 10-15s, connect USB, hold Home+Power together 10s, let go of Power, keep holding Home 10s; let go when DFU appears" \
  "${DFU_WAIT_SECONDS:-300}" || exit 1

# The long install can let udev rebind apple_mfi_fastcharge. Re-apply the same
# USB profile that the proven boot uses, immediately before Orchard, so the
# reference launch does not race the MFI driver.
notify_step "$SCOPE" "applying the ${PROFILE:-baseline} USB profile before the reference launch"
host_apply_profile "${PROFILE:-baseline}" "$(dfu_dir)" || {
  notify_fail "$SCOPE" "could not apply the USB profile; not launching Orchard"
  notify_info "$SCOPE" "inspect ./debug/host.sh and ./debug/udev.sh"
  exit 1
}

if [ -n "$(orchard_launchers)" ]; then
  notify_fail "$SCOPE" "an Orchard launcher is already running; refusing a second launch"
  orchard_launchers | sed 's/^/  /'
  exit 1
fi

pidfile="$PIPELINE_LOG_DIR/80-launch.pid"
statusfile="$PIPELINE_LOG_DIR/80-launch.status"
outfile="$PIPELINE_LOG_DIR/80-launch.out"
launchlog="$PIPELINE_LOG_DIR/80-launch-$(date +%H%M%S).log"
rm -f "$pidfile" "$statusfile"
: >"$outfile"
: >"$launchlog"
command -v setsid >/dev/null 2>&1 || {
  notify_fail "$SCOPE" "setsid is required to detach the reference launcher"
  exit 1
}

if patch_timing_is_auto; then
  notify_action "$SCOPE" "at PATCH: keep hands off the cable; Orchard resets USB and the port itself"
else
  notify_action "$SCOPE" "at PATCH follow the manual replug countdown; HOLD Home while plugging back and keep holding Home ~5s"
fi
notify_step "$SCOPE" "starting scripts/core/orchard-stable.sh launch --ibss for the installed system"
setsid bash -c '
  exec 9>&- 2>/dev/null || true
  printf "%s\n" "$$" >"$1"
  shift
  statusfile=$1
  shift
  "$@"
  rc=$?
  printf "%s\n" "$rc" >"$statusfile"
  exit "$rc"
' _ "$pidfile" "$statusfile" \
  env -u ORCHARD_PATCHED "$ORCHARD_STABLE" launch --ibss --busy-cpu --wait 0 --log "$launchlog" \
  >"$outfile" 2>&1 &
launcher=$!

# The Orchard launcher inherited the full CPU affinity mask when forked above.
# Pin only this stage's own polling loop to the housekeeping core so it cannot
# preempt gaster on its --busy-cpu core.
cpu_pin_self

for _ in $(seq 1 50); do
  [ -s "$pidfile" ] && break
  sleep 0.1
done
if [ ! -s "$pidfile" ]; then
  notify_fail "$SCOPE" "the reference launcher did not publish its pid"
  tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
  exit 1
fi
pid=$(cat "$pidfile")
case "$pid" in
  ''|*[!0-9]*)
    notify_fail "$SCOPE" "invalid launcher pid '$pid'"
    exit 1
    ;;
esac
engine_record "$pid" "$outfile"
notify_info "$SCOPE" "launcher pid=$pid output=$outfile orchard-log=$launchlog"

# 3. Show Orchard's live output and the PATCH/replug prompts. The raw tail
#    writes to /dev/tty, not this stage's stdout, so it cannot keep run_stage's
#    pipe open after stage 80 exits.
tty_tail_pid=""
orchard_watch_pid=""
PATCH_HELPER_PID_FILE="$PIPELINE_LOG_DIR/80-replug-helper.pid"
cleanup_watchers() {
  patch_stop_helper
  [ -n "$tty_tail_pid" ] && pipeline_kill_tree "$tty_tail_pid" 2>/dev/null || true
  [ -n "$orchard_watch_pid" ] && pipeline_kill_tree "$orchard_watch_pid" 2>/dev/null || true
  pipeline_kill_children
}
trap cleanup_watchers EXIT INT TERM

if [ -r /dev/tty ] && [ -w /dev/tty ]; then
  cpu_housekeeping tail -n +1 -F "$outfile" >/dev/tty 2>&1 9>&- &
  tty_tail_pid=$!
fi

(
  cpu_pin_self
  patch_watch_reset
  while IFS= read -r line; do
    patch_watch_line replug "$line"
  done < <(tail -n +1 -F "$launchlog" 2>/dev/null 9>&-)
) 9>&- &
orchard_watch_pid=$!

# 4. Wait for the m1n1/Orchard gadget. A launcher that exits 0 may still have
#    handed off; allow a short grace, then fail rather than wait forever.
limit=${BOOT_WAIT_SECONDS:-900}
start=$(date +%s)
dead_since=""
saw_recovery=0
while :; do
  if usb_has_product 1014; then
    notify_ok "$SCOPE" "05ac:1014 is present"
    break
  fi
  if usb_has_product 12ab || usb_has_product 12a8; then
    notify_fail "$SCOPE" "the iPad booted normal iOS (05ac:12ab/12a8), not the installed Linux"
    notify_action "$SCOPE" "power it off completely and re-enter DFU from off; do not retry in place"
    exit 1
  fi
  if [ "$saw_recovery" = 0 ] && usb_has_product 1281; then
    notify_info "$SCOPE" "Recovery 05ac:1281 seen; normal during iBSS/iBEC/m1n1, continuing"
    saw_recovery=1
  fi
  if ! kill -0 "$pid" 2>/dev/null; then
    if [ -z "$dead_since" ]; then
      dead_since=$(date +%s)
      rc=$(cat "$statusfile" 2>/dev/null || echo unknown)
      notify_warn "$SCOPE" "reference launcher exited rc=$rc; waiting 15s for the gadget"
    elif [ $(( $(date +%s) - dead_since )) -ge 15 ]; then
      notify_fail "$SCOPE" "launcher exited and no 05ac:1014 appeared"
      tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
      notify_action "$SCOPE" "power off, re-enter DFU, then retry ./pipeline/run.sh install --from 80-boot-installed"
      exit 1
    fi
  fi
  elapsed=$(($(date +%s) - start))
  if [ "$elapsed" -ge "$limit" ]; then
    notify_fail "$SCOPE" "timeout after ${limit}s waiting for 05ac:1014"
    tail -20 "$outfile" 2>/dev/null | sed 's/^/  /' || true
    exit 1
  fi
  sleep 1
done

# 5. Configure NCM and wait for SSH. This is the stage's success criterion.
ifc=$(ncm_wait "${NCM_WAIT_SECONDS:-90}" "$SCOPE") || exit 1
notify_info "$SCOPE" "NCM interface: $ifc"
if ! net_ncm_has_ip "$ifc"; then
  need_root || {
    notify_fail "$SCOPE" "root is needed to add 172.16.42.2/30"
    notify_info "$SCOPE" "  sudo ip addr add 172.16.42.2/30 dev $ifc"
    notify_info "$SCOPE" "  sudo ip link set $ifc up"
    exit 1
  }
fi
net_ensure_ncm_ip || {
  notify_fail "$SCOPE" "could not add 172.16.42.2/30 to $ifc"
  notify_info "$SCOPE" "  sudo ip addr add 172.16.42.2/30 dev $ifc"
  notify_info "$SCOPE" "  sudo ip link set $ifc up"
  exit 1
}
guest_wait "${GUEST_WAIT_SECONDS:-1800}" "$SCOPE" || {
  notify_fail "$SCOPE" "installed system did not answer SSH"
  notify_info "$SCOPE" "inspect ./debug/gadget.sh ; ./debug/net.sh ; ./debug/logs.sh"
  exit 1
}

src=$(guest_root_source)
notify_info "$SCOPE" "installed guest root: ${src:-unknown}"
if [ "$src" != "/dev/asp0n1p2" ]; then
  notify_fail "$SCOPE" "expected /dev/asp0n1p2, got '${src:-unknown}'"
  exit 1
fi

gate_set INSTALLED_BOOT_OK 1
notify_ok "$SCOPE" "INSTALLED_BOOT_OK=1; next stage verifies the installed OS"
