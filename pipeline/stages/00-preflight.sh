#!/usr/bin/env bash
# STAGE 00-preflight — read-only host, kit and image checks.
# Responsibility: prove the host and the selected artifacts are usable before
# any USB or host change. No DFU wait, no USB write, no udev/usbmuxd change.
set -uo pipefail
PIPELINE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib.sh
. "$PIPELINE_DIR/lib.sh"
cd "$ROOT" || exit 2
require_pipeline_parent || exit 2

SCOPE=preflight
FAILS=0
WARNS=0
fail() { notify_fail "$SCOPE" "$*"; FAILS=$((FAILS + 1)); }
warn() { notify_warn "$SCOPE" "$*"; WARNS=$((WARNS + 1)); }
ok()   { notify_ok "$SCOPE" "$*"; }

notify_section "stage 00-preflight"
notify_info "$SCOPE" "mode=$MODE profile=$PROFILE image=${IMAGE:-none}"
notify_info "$SCOPE" "read-only: this stage does not touch USB, udev, usbmuxd or the device"

# 1. Mode, profile and image.
case "$MODE" in
  reference|disk) ok "mode=$MODE" ;;
  *) fail "unknown mode '${MODE:-unset}' (use reference or disk)" ;;
esac
case "$PROFILE" in
  baseline|minimal) ok "profile=$PROFILE" ;;
  *) fail "unknown profile '${PROFILE:-unset}' (use baseline or minimal)" ;;
esac

if [ "$MODE" = "disk" ]; then
  if [ -z "${IMAGE:-}" ]; then
    fail "disk mode has no image; pass --image PATH or use the verified default"
  elif [ ! -f "$IMAGE" ]; then
    fail "disk image missing: $IMAGE"
  elif [ ! -r "$IMAGE" ]; then
    fail "disk image is not readable: $IMAGE"
  else
    bytes=$(image_size "$IMAGE")
    ok "image: $IMAGE (${bytes} bytes)"
    if [ "$IMAGE" = "$(image_verified_path)" ]; then
      if [ "$bytes" = "$VERIFIED_IMAGE_BYTES" ]; then
        ok "verified v3 image size is $VERIFIED_IMAGE_BYTES bytes"
      else
        fail "verified v3 image has unexpected size: $bytes (want $VERIFIED_IMAGE_BYTES)"
      fi
      digest=$(image_expected_sha256 "$IMAGE" || true)
      if [ -n "$digest" ]; then
        ok "expected SHA-256 from $(basename "$VERIFIED_SUMS"): $digest"
        notify_action "$SCOPE" "full 32 GB hashing is not run here; use ./debug/image.sh --hash to verify"
      else
        warn "no SHA-256 entry for $IMAGE in $VERIFIED_SUMS"
      fi
    else
      warn "image is not the verified v3 build: $IMAGE"
      notify_info "$SCOPE" "verified default: $(image_verified_path)"
      digest=$(image_expected_sha256 "$IMAGE" || true)
      [ -n "$digest" ] && ok "expected SHA-256 from a local sums file: $digest" ||
        warn "no local SHA-256 entry for this explicit image"
    fi
    if [ -f "$(dirname "$IMAGE")/manifest.json" ]; then
      ok "image manifest present: $(dirname "$IMAGE")/manifest.json"
    else
      warn "no manifest.json next to the image; provenance is not self-described"
    fi
  fi

  if lsblk 2>/dev/null | grep -qi 'nbd'; then
    fail "an NBD device is present; stop the old disk server before a new boot"
  else
    ok "no NBD device in use"
  fi
  if mount 2>/dev/null | grep -qiE 'nbd|ipad-work'; then
    fail "an NBD/ipad-work mount is present; unmount/stop it first"
  else
    ok "no NBD/ipad-work mount"
  fi

  patched=${ORCHARD_PATCHED:-$HOME/.local/bin/orchard-disklog}
  if [ -x "$patched" ]; then
    ok "patched disk Orchard binary: $patched"
  else
    fail "patched disk Orchard binary missing: $patched"
  fi
else
  ok "reference mode: no host image or NBD gate required"
fi

# 2. Boot kit.
for f in "$ENGINE_WRAPPER" "$ROOT/pipeline/engine/boot-engine.sh" \
         "$ROOT/scripts/core/preflight-ipad-boot.sh" "$ROOT/scripts/core/orchard-rule.users" \
         "$ORCHARD_STABLE" "$ROOT/lib/notify.sh" "$ROOT/lib/usb.sh"; do
  if [ -f "$f" ]; then
    ok "kit: $f"
  else
    fail "missing kit file: $f"
  fi
done
[ -x "$ORCHARD_STABLE" ] || fail "Orchard wrapper is not executable: $ORCHARD_STABLE"

for cmd in flock setsid ssh scp python3 stat; do
  if command -v "$cmd" >/dev/null 2>&1; then
    ok "command: $cmd"
  else
    fail "required command missing: $cmd"
  fi
done

# 3. Competing processes (the broad pattern also catches proot/orchard-patched).
busy=$(pipeline_busy_processes)
if [ -n "$busy" ]; then
  fail "a competing Orchard/installer/restore process is already running:"
  printf '%s\n' "$busy" | sed 's/^/  /'
else
  ok "no competing Orchard/installer/restore process"
fi
if pgrep -f '[g]aster' >/dev/null 2>&1; then
  fail "gaster is already running; stop it first"
else
  ok "no gaster process"
fi
if pgrep -f 'checkra1n-53154d87594cf67c[.]real' >/dev/null 2>&1; then
  fail "checkra1n is already running; stop it first"
else
  ok "no checkra1n process"
fi

# 4. Host shape. Rule 70 and usbmuxd are stage 10's job, so only report.
for dir in "${UDEV_RULE_DIRS[@]}"; do
  if [ -e "$dir/71-orchard-unbind-mfi.rules" ]; then
    fail "rule 71 is present: $dir/71-orchard-unbind-mfi.rules"
  fi
done
if [ -f "$RULE_70" ]; then
  ok "rule 70 already installed: $RULE_70"
else
  warn "rule 70 is not installed yet; 10-dfu will install it"
fi
if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
  warn "usbmuxd is active; 10-dfu will stop it"
else
  ok "usbmuxd inactive"
fi
if lsmod 2>/dev/null | grep -q '^apple_mfi_fastcharge[[:space:]]'; then
  warn "apple_mfi_fastcharge is loaded; the boot engine's profile owns unbind/unload"
else
  ok "apple_mfi_fastcharge unloaded"
fi
case "$(uname -r)" in
  7.3.9*)
    # No recorded PWND success on 7.3.9 (all 2026-12-18 attempts stalled at
    # PATCH enumeration); recorded wins ran 7.3.7. See preflight-ipad-boot.sh.
    warn "host kernel $(uname -r) has no recorded PWND success; wins ran 7.3.7 (gen37/7.3.8 is oldest retained)"
    ;;
  *)
    ok "host kernel $(uname -r)"
    ;;
esac

# 5. Current USB state is informational only; DFU belongs to 10-dfu.
apple=$(usb_apple_devices)
if [ -z "$apple" ]; then
  ok "no 05ac device on USB"
else
  while read -r d p; do
    notify_info "$SCOPE" "Apple USB: $(basename "$d") 05ac:$p ($(usb_mode_name "$p"))"
  done <<<"$apple"
fi

notify_section "preflight result"
if [ "$FAILS" -gt 0 ]; then
  notify_fail "$SCOPE" "NOT READY: $FAILS failure(s), $WARNS warning(s); nothing was changed"
  exit 1
fi
if [ "$WARNS" -gt 0 ]; then
  notify_ok "$SCOPE" "READY WITH WARNINGS: $WARNS warning(s); nothing was changed"
else
  notify_ok "$SCOPE" "READY: all read-only checks passed"
fi
