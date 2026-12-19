#!/usr/bin/env bash
# Read-only preflight for booting ipad-work on the iPad.
# Does not touch USB, does not start DFU/exploits, does not modify files.
#
# Inputs:
#   MODE=reference|disk          default reference
#   PROFILE=baseline|minimal     default baseline
#   IMAGE=/path/to/image.img     required for disk (run.sh supplies a default)
#   PREFLIGHT_CONTEXT=pre-dfu|post-usb|standalone
#       pre-dfu  : stage 10-dfu, before 20-boot; no DFU required, MFI deferred
#       post-usb : stage 30, after the profile was applied; DFU expected
#       standalone (default): check everything that is currently present
#   ORCHARD_ALLOW_MFI=1          defer a bound MFI driver to the launch stage
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
OUT=${OUT:-$ROOT/build/arch-distro/out}
REL=${REL:-$OUT/releases/dev-20261205-ipad-work-arch3-offline}
MANIFEST="$REL/manifest.json"
MODE=${MODE:-reference}
PROFILE=${PROFILE:-baseline}
CONTEXT=${PREFLIGHT_CONTEXT:-standalone}
cd "$ROOT" || exit 2

fail=0
warn=0

pass() { printf 'PASS  %s\n' "$*"; }
note() { printf 'WARN  %s\n' "$*"; warn=$((warn + 1)); }
bad()  { printf 'FAIL  %s\n' "$*"; fail=$((fail + 1)); }

echo "== ipad-work boot preflight =="
echo "repo:    $ROOT"
echo "mode:    $MODE (profile $PROFILE, context $CONTEXT)"
[ "$MODE" = disk ] && echo "image:   ${IMAGE:-unset}"
echo "host:    kernel $(uname -r); system $(readlink -f /run/current-system 2>/dev/null || echo '?')"
echo

# 0. Host kernel. Correction (2026-12-18, from journalctl --list-boots):
# both recorded successes (2026-12-06 15:26 and 20:21) ran linux 7.3.7; an
# older version of this comment claiming 7.3.6 wins was wrong. Every
# 2026-12-18 PATCH attempt ran 7.3.9 and stalled in post-PATCH enumeration
# (-110 descriptor loop -> Recovery) on both USB ports, in auto and manual
# timing, with Orchard port reset on and off. No PWND success is recorded
# on 7.3.9. Warn rather than fail: the operator may be testing deliberately
# (e.g. a fresh-host-reboot retry on 7.3.9 to separate uptime from kernel).
# No 7.3.7 generation is retained any more; oldest retained is gen37 (7.3.8).
case "$(uname -r)" in
  7.3.9*)
    note "host kernel $(uname -r) has no recorded PWND success; all 2026-12-18 attempts stalled at PATCH enumeration. Wins ran 7.3.7; try a fresh reboot retry, or gen37 (7.3.8)"
    ;;
  *)
    pass "host kernel $(uname -r)"
    ;;
esac

case "$MODE" in
  reference|disk) ;;
  *) bad "unknown MODE=$MODE (use reference or disk)" ;;
esac
case "$PROFILE" in
  baseline|minimal) ;;
  *) bad "unknown PROFILE=$PROFILE (use baseline or minimal)" ;;
esac

# 1. Images. Reference mode boots the installed Orchard system and does not
# need the host-backed release images; disk mode checks the selected image and
# its own manifest when one exists.
if [ "$MODE" = disk ]; then
  sel=${IMAGE:-}
  if [ -z "$sel" ]; then
    bad "disk mode needs IMAGE=/path/to/ipad-work-arch-disk.img"
  elif [ ! -f "$sel" ]; then
    bad "selected disk image missing: $sel"
  else
    pass "selected image: $sel ($(stat -c %s "$sel") bytes)"
    sel_manifest=$(dirname "$sel")/manifest.json
    if [ -f "$sel_manifest" ]; then
      pass "selected image manifest: $sel_manifest"
    else
      note "no manifest.json next to the selected image; provenance is unverified"
    fi
  fi
else
  pass "reference mode: installed Orchard system, no host image required"
fi

# 2. Hardware gate: NBD timeout must be in the patched disk-root helper
#    (or in a rebuilt initramfs, for older releases). Only disk mode serves
#    storage over NBD, so reference mode is not gated by it.
if [ "$MODE" = disk ]; then
  if [ -f "$MANIFEST" ]; then
    gate=$(python3 - "$MANIFEST" <<'PY'
import hashlib, json, os, sys
d = json.load(open(sys.argv[1]))
dr = d.get("disk_root", {})
if dr.get("patched") and dr.get("helper_sha256") and dr.get("cache_component"):
    path = dr["cache_component"]
    ok = os.path.isfile(path)
    if ok:
        with open(path, "rb") as f:
            ok = hashlib.sha256(f.read()).hexdigest() == dr["helper_sha256"]
    print("disk_root" if ok else "helper_mismatch")
elif d.get("initramfs", {}).get("initramfs_rebuilt"):
    print("initramfs")
else:
    print("missing")
PY
)
    case "$gate" in
      disk_root)       pass "disk-root NBD helper patched (hash verified)" ;;
      initramfs)       pass "initramfs NBD timeout patch present (manifest)" ;;
      helper_mismatch) bad "disk-root helper hash mismatch; restore/rebuild before boot" ;;
      *)               bad "NBD timeout patch not present in disk-root helper/initramfs; hardware boot blocked (RUNBOOK 3.5)" ;;
    esac
  else
    bad "offline release manifest missing: $MANIFEST"
  fi
else
  pass "reference mode: NBD helper gate not required"
fi

# 3. No previous launcher / exploit processes
if pgrep -f '[o]rchard(-[a-z]+)?[[:space:]]+launch([[:space:]]|$)' >/dev/null 2>&1; then
  bad "orchard launcher still running; stop it first (./debug/processes.sh)"
else
  pass "no orchard launcher"
fi

if pgrep -f 'checkra1n-53154d87594cf67c[.]real' >/dev/null 2>&1; then
  bad "checkra1n still running; stop it first"
else
  pass "no checkra1n"
fi

if pgrep -f '[g]aster' >/dev/null 2>&1; then
  bad "gaster still running; stop it first"
else
  pass "no gaster"
fi

# 4. No NBD / no ipad mounts. Only disk mode uses NBD.
if [ "$MODE" = disk ]; then
  if lsblk 2>/dev/null | grep -qi 'nbd'; then
    bad "NBD device present; stop the old disk server"
  else
    pass "no NBD devices"
  fi

  if mount 2>/dev/null | grep -qiE 'nbd|ipad-work'; then
    bad "NBD/ipad mount present; unmount/stop first"
  else
    pass "no NBD/ipad mounts"
  fi
else
  pass "reference mode: no NBD device expected"
fi

# 5. udev rules
if [ -f /run/udev/rules.d/70-orchard-installer.rules ]; then
  if grep -q 'port/quirks' /run/udev/rules.d/70-orchard-installer.rules; then
    pass "rule 70 installed (old-scheme port quirk present)"
  else
    bad "rule 70 installed but lacks the old-scheme port quirk (stage 10-dfu refreshes it)"
  fi
else
  bad "rule 70 missing (run ./pipeline/run.sh --from 10-dfu, or install scripts/core/orchard-rule.users)"
fi

if [ -f /run/udev/rules.d/71-orchard-unbind-mfi.rules ]; then
  bad "rule 71 present; remove it (it breaks checkra1n serial/interface)"
else
  pass "rule 71 absent"
fi

# 6. usbmuxd
if systemctl is-active --quiet usbmuxd.service 2>/dev/null; then
  bad "usbmuxd active; stop it before DFU work"
else
  pass "usbmuxd inactive"
fi

# 6b. Apple MFi fast-charge driver. Loading it is not fatal; binding it to the
# one DFU device is. 20-boot's engine applies the profile and makes the
# final decision, so pre-dfu only reports and post-usb defers.
mfi_defer=0
case "$CONTEXT" in
  pre-dfu|post-usb) mfi_defer=1 ;;
esac
[ "${ORCHARD_ALLOW_MFI:-0}" = 1 ] && mfi_defer=1

if lsmod 2>/dev/null | grep -q '^apple_mfi_fastcharge[[:space:]]'; then
  if [ "$mfi_defer" = 1 ]; then
    note "apple_mfi_fastcharge is loaded; binding is handled by the USB profile/launch stage"
  else
    note "apple_mfi_fastcharge is loaded; ensure it is not bound to the DFU device"
  fi
else
  pass "apple_mfi_fastcharge unloaded"
fi

# 7. Apple USB state
dfu_count=0
if command -v lsusb >/dev/null 2>&1; then
  apple=$(lsusb -d 05ac: 2>/dev/null || true)
else
  apple=""
fi
for d in /sys/bus/usb/devices/*; do
  [ -r "$d/idVendor" ] || continue
  [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
  prod=$(cat "$d/idProduct" 2>/dev/null)
  drv=$(readlink "$d/driver" 2>/dev/null || echo none)
  echo "INFO  Apple USB: $d product=$prod driver=$drv"
  if [ "$prod" = "1227" ]; then
    dfu_count=$((dfu_count + 1))
    for i in "$d"/*:*; do
      [ -d "$i" ] || continue
      echo "      interface=$(basename "$i") driver=$(readlink "$i/driver" 2>/dev/null || echo none)"
    done
    bus=$(printf '%03d' "$(cat "$d/busnum" 2>/dev/null)" 2>/dev/null)
    dev=$(printf '%03d' "$(cat "$d/devnum" 2>/dev/null)" 2>/dev/null)
    node="/dev/bus/usb/$bus/$dev"
    if [ -w "$node" ]; then
      pass "DFU node writable by current user: $node"
    elif [ "$CONTEXT" = post-usb ]; then
      bad "DFU node not writable after USB preparation: $node"
    else
      note "DFU node not writable yet ($node); 10-dfu will trigger udev"
    fi
    if printf '%s\n' "$drv" | grep -q 'apple-mfi-fastcharge'; then
      if [ "$mfi_defer" = 1 ]; then
        note "MFI is bound to $(basename "$d"); the selected profile/launch stage owns this"
      else
        bad "MFI driver bound to $d; the 20-boot engine profile must unbind it before gaster"
      fi
    else
      pass "MFI driver not bound to $d"
    fi
  fi
done

if [ "$dfu_count" -eq 0 ]; then
  if [ "$CONTEXT" = post-usb ]; then
    bad "no 05ac:1227 after USB preparation; the device left DFU"
  elif [ -z "$apple" ]; then
    pass "no Apple USB device"
  else
    note "Apple device present but not in DFU"
  fi
elif [ "$dfu_count" -gt 1 ]; then
  bad "multiple DFU devices ($dfu_count); disconnect all but the iPad"
fi

if [ -n "$apple" ]; then
  note "device already on USB; decide whether to use it or power-cycle/DFU"
  if printf '%s\n' "$apple" | grep -q '12a8'; then
    note "Apple device in normal mode (12a8) present; do NOT run DFU/checkm8 against it"
  fi
  if printf '%s\n' "$apple" | grep -q '1227' && printf '%s\n' "$apple" | grep -q '12a8'; then
    note "both DFU (1227) and normal-mode (12a8) Apple devices are connected; verify which is the iPad before doing anything"
  fi
fi

# 8. Optional hash check (release artifacts only; slow).
if [ "${1:-}" = "--hash" ]; then
  echo
  echo "== hashes (slow) =="
  while read -r sum path; do
    if [ ! -f "$path" ]; then
      note "hash target missing: $path"
      continue
    fi
    got=$(sha256sum "$path" | awk '{print $1}')
    if [ "$got" = "$sum" ]; then
      pass "hash ok: $path"
    else
      bad "hash mismatch: $path (expected $sum, got $got)"
    fi
  done <<SUMS
2d82d780b7ae542485c7065ac6881f47f4fe033d2ef955fa14be51786496ebc0  $REL/root.ext4
3ccf22fe4ba4d8cfb26eaf00a3fb3cfe59679d96ef35453643f9adae3f8b00ba  $REL/ipad-work-arch-disk.img
SUMS
fi

echo
if [ "$fail" -gt 0 ]; then
  echo "RESULT: NOT READY ($fail fail, $warn warn)"
  exit 1
fi
if [ "$warn" -gt 0 ]; then
  echo "RESULT: READY WITH WARNINGS ($warn warn)"
  exit 0
fi
echo "RESULT: READY"
exit 0
