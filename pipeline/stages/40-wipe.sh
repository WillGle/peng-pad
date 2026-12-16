#!/usr/bin/env bash
# STAGE 40-wipe — dry-run, then wipe ONLY /dev/asp0n1.
# Responsibility: prove the running guest is host-backed (/dev/nbd*), run the
# guest wipe in dry-run, require ALLOW_INTERNAL=1 and a typed ERASE, erase the
# iPadOS GPT, verify no partitions remain, then set WIPE_OK.
# No install, no poweroff, no DFU launch.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=wipe
notify_section "stage 40-wipe"
notify_info "$SCOPE" "this stage is destructive and only touches /dev/asp0n1 inside the guest"

require_allow_internal || exit 1
gate_require BOOT_OK "the wipe stage" || exit 1
if [ "$MODE" != "disk" ]; then
  notify_fail "$SCOPE" "install/wipe requires MODE=disk (checkpoint mode=$MODE)"
  exit 1
fi
if [ ! -r "$PASSWORD_FILE" ]; then
  notify_fail "$SCOPE" "missing guest sudo password file: $PASSWORD_FILE"
  exit 1
fi
if [ ! -f "$WIPE_SCRIPT" ]; then
  notify_fail "$SCOPE" "missing guest wipe script: $WIPE_SCRIPT"
  exit 1
fi
if usb_has_product 1014; then
  :
else
  notify_fail "$SCOPE" "05ac:1014 is not present; boot the host-backed guest first"
  notify_action "$SCOPE" "run ./pipeline/run.sh (boot) to BOOT_OK, then ./pipeline/run.sh install"
  exit 1
fi

if ! guest_alive; then
  notify_fail "$SCOPE" "guest SSH is not reachable at $GUEST"
  notify_action "$SCOPE" "run ./debug/guest.sh, then ./pipeline/run.sh install --from 40-wipe"
  exit 1
fi

root_src=$(guest_root_source)
notify_info "$SCOPE" "guest root: ${root_src:-unknown}"
case "$root_src" in
  /dev/nbd*) notify_ok "$SCOPE" "guest is host-backed ($root_src); wiping asp0n1 is safe for the running system" ;;
  *)
    notify_fail "$SCOPE" "guest root is '$root_src', not /dev/nbd*"
    notify_info "$SCOPE" "refusing to wipe: this could destroy the running system"
    exit 1
    ;;
esac

install_preflight "$SCOPE" running-guest || exit 1

notify_step "$SCOPE" "copying the wipe helper to the guest"
scp "${GUEST_SSH_OPTS[@]}" "$WIPE_SCRIPT" "$GUEST:/tmp/wipe-asp0n1.sh" >/dev/null ||
  { notify_fail "$SCOPE" "scp of the wipe helper failed"; exit 1; }

run_wipe() {
  local envspec=$1
  guest_ssh "sudo -S -p '' env $envspec sh /tmp/wipe-asp0n1.sh" <"$PASSWORD_FILE"
}

notify_step "$SCOPE" "dry-run: no write is made"
dry=$(run_wipe DRY_RUN=1 2>&1) || {
  printf '%s\n' "$dry"
  notify_fail "$SCOPE" "wipe dry-run failed; nothing was written"
  exit 1
}
printf '%s\n' "$dry"
printf '%s\n' "$dry" | grep -q 'DRY RUN OK' ||
  { notify_fail "$SCOPE" "dry-run did not report DRY RUN OK"; exit 1; }
notify_ok "$SCOPE" "dry-run OK; the path is /dev/asp0n1 only"

notify_warn "$SCOPE" "next command removes the iPadOS GPT on /dev/asp0n1"
notify_warn "$SCOPE" "iPadOS will no longer boot; rollback is IPSW + idevicerestore (docs/reference/ROLLBACK-IPADOS.md)"
confirm_erase "Wipe the iPadOS GPT on /dev/asp0n1?" || exit 1

notify_step "$SCOPE" "erasing /dev/asp0n1"
out=$(run_wipe ERASE=1 2>&1) || {
  printf '%s\n' "$out"
  notify_fail "$SCOPE" "wipe failed; inspect the output above"
  exit 1
}
printf '%s\n' "$out"
printf '%s\n' "$out" | grep -q 'OK: /dev/asp0n1 has no partitions' ||
  { notify_fail "$SCOPE" "wipe output did not confirm an empty asp0n1"; exit 1; }

if guest_ssh 'sfdisk -l /dev/asp0n1 2>/dev/null | grep -qE "^/dev/asp0n1p"'; then
  notify_fail "$SCOPE" "partitions are still present on /dev/asp0n1"
  exit 1
fi
notify_ok "$SCOPE" "verified: /dev/asp0n1 has no partitions"

gate_set WIPE_OK 1
notify_ok "$SCOPE" "WIPE_OK=1; next stage powers the guest off"
