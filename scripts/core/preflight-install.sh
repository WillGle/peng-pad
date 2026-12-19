#!/usr/bin/env bash
# Read-only preflight for a full-disk Omarchy A install on iPad Air 1 (j71).
# Does not touch the iPad, NAND, GPT or any installer state.
#
# Usage: scripts/core/preflight-install.sh [--allow-no-device] [--skip-ipsw-hash]
#        [--allow-orchard-disk]
#   --allow-orchard-disk : accept the Orchard disk server used by a running
#                          host-backed guest (stage 40-wipe).
# Exit: 0 = all hard checks pass (warnings allowed), 1 = at least one failure.
set -uo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
INDEX=${ORCHARD_INDEX:-https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.8/index.toml}
ORCHARD_BIN=${ORCHARD_BIN:-$ROOT/scripts/core/orchard-stable.sh}
IPSW=$ROOT/firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw
IPSW_BYTES=2963007018
IPSW_SHA=8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
ALLOW_NO_DEVICE=0
SKIP_IPSW_HASH=0
ALLOW_ORCHARD_DISK=0
for arg in "$@"; do
  case "$arg" in
    --allow-no-device) ALLOW_NO_DEVICE=1 ;;
    --skip-ipsw-hash) SKIP_IPSW_HASH=1 ;;
    --allow-orchard-disk) ALLOW_ORCHARD_DISK=1 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

PASS=0; WARN=0; FAIL=0
section() { printf '\n== %s ==\n' "$*"; }
ok()    { printf 'PASS  %s\n' "$*"; PASS=$((PASS+1)); }
warn()  { printf 'WARN  %s\n' "$*"; WARN=$((WARN+1)); }
bad()   { printf 'FAIL  %s\n' "$*"; FAIL=$((FAIL+1)); }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

section "host tools"
for c in curl python3 jq sha256sum lsusb stat grep; do
  if command -v "$c" >/dev/null 2>&1; then ok "command $c"; else bad "missing command $c"; fi
done
if command -v script >/dev/null 2>&1; then ok "command script (PTY installer)"; else bad "missing script"; fi

section "Orchard"
if [ -x "$ORCHARD_BIN" ]; then
  ok "Orchard wrapper: $ORCHARD_BIN"
  ver=$("$ORCHARD_BIN" --version 2>&1 | head -1)
  ok "$ver"
else
  bad "Orchard wrapper not executable: $ORCHARD_BIN"
fi
doctor=$("$ORCHARD_BIN" doctor 2>&1 || true)
if printf '%s\n' "$doctor" | grep -q 'USB access.*ready'; then
  ok "Orchard doctor: USB access ready"
else
  bad "Orchard doctor: USB access NOT ready; run scripts/core/setup-udev.sh (or orchard setup usb)"
  printf '%s\n' "$doctor" | sed -n '1,12p'
fi

section "release index"
if ! curl -fsSL --max-time 30 "$INDEX" -o "$TMP/index.toml"; then
  bad "cannot download index: $INDEX"
else
  ok "downloaded index"
  if ! python3 - "$TMP/index.toml" >"$TMP/index.env" <<'PY'
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
def q(v):
    s = str(v).replace("'", "'\\''")
    return "'" + s + "'"
if d.get("schema") != 2 or d.get("kind") != "orchard.index":
    raise SystemExit("bad index schema/kind")
r = d.get("release") or {}
for k in ("url", "sha256", "bytes"):
    if k not in r:
        raise SystemExit(f"missing release.{k}")
print(f"REL_URL={q(r['url'])}")
print(f"REL_SHA={q(r['sha256'])}")
print(f"REL_BYTES={q(r['bytes'])}")
print(f"IDX_DISTRO={q(d.get('distro',''))}")
PY
  then
    bad "index is not a valid Orchard release index"
  else
    . "$TMP/index.env"
    ok "index schema=2 kind=orchard.index distro=$IDX_DISTRO"
    if curl -fsSL --max-time 30 "$REL_URL" -o "$TMP/release.toml"; then
      got=$(sha256sum "$TMP/release.toml" | awk '{print $1}')
      if [ "$got" = "$REL_SHA" ]; then
        ok "release.toml SHA-256 matches"
      else
        bad "release.toml SHA-256 mismatch: got $got expected $REL_SHA"
      fi
      size=$(stat -c %s "$TMP/release.toml")
      if [ "$size" = "$REL_BYTES" ]; then ok "release.toml size $size"; else warn "release.toml size $size != $REL_BYTES"; fi
    else
      bad "cannot download release.toml: $REL_URL"
    fi
  fi
fi

section "release contents"
if [ -s "$TMP/release.toml" ]; then
  if python3 - "$TMP/release.toml" >"$TMP/release.env" <<'PY'
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
def q(v):
    s = str(v).replace("'", "'\\''")
    return "'" + s + "'"
if d.get("kind") != "orchard.install":
    raise SystemExit("not an orchard.install release")
p = (d.get("platforms") or {}).get("apple-4k") or {}
if "j71" not in (p.get("boards") or []):
    raise SystemExit("release does not list board j71")
root = d.get("root") or {}
layer = p.get("layer") or {}
for k in ("url", "sha256", "bytes"):
    if k not in root:
        raise SystemExit(f"missing root.{k}")
    if k not in layer:
        raise SystemExit(f"missing platform layer.{k}")
print(f"REL_KIND={q(d.get('kind'))}")
print(f"REL_DISTRO={q(d.get('distro',''))}")
print(f"REL_VERSION={q(d.get('version',''))}")
print(f"ROOT_URL={q(root['url'])}")
print(f"ROOT_SHA={q(root['sha256'])}")
print(f"ROOT_BYTES={q(root['bytes'])}")
print(f"LAYER_SHA={q(layer['sha256'])}")
print(f"LAYER_BYTES={q(layer['bytes'])}")
print(f"BOOT_METHOD={q(d.get('boot_method',''))}")
print(f"DEFAULT_ROOT={q((d.get('install') or {}).get('default_root',''))}")
PY
  then
    . "$TMP/release.env"
    ok "release $REL_DISTRO $REL_VERSION ($REL_KIND)"
    ok "apple-4k boards include j71"
    ok "boot_method=$BOOT_METHOD default_root=$DEFAULT_ROOT"
    for pair in "root:$ROOT_SHA:$ROOT_BYTES" "platform layer:$LAYER_SHA:$LAYER_BYTES"; do
      name=${pair%%:*}; rest=${pair#*:}; sha=${rest%%:*}; bytes=${rest##*:}
      cache=$HOME/.cache/orchard/files/$sha
      if [ -f "$cache" ]; then
        size=$(stat -c %s "$cache")
        if [ "$size" = "$bytes" ]; then ok "$name cached and size matches ($size bytes)"; else warn "$name cache size $size != $bytes"; fi
      else
        warn "$name not cached; installer will download it"
      fi
    done
  else
    bad "release.toml is not a valid Orchard install release for j71"
  fi
fi

section "account secrets"
if [ -r "$ROOT/secrets/password.txt" ]; then
  n=$(tr -d '\n' <"$ROOT/secrets/password.txt" | wc -c)
  if [ "$n" -ge 8 ]; then ok "account password length >= 8"; else bad "account password shorter than 8 chars"; fi
else
  bad "missing secrets/password.txt"
fi
if [ -r "$ROOT/secrets/pin.txt" ] && grep -qE '^[0-9]{6}$' "$ROOT/secrets/pin.txt"; then
  ok "6-digit PIN file valid"
else
  bad "secrets/pin.txt is not exactly 6 digits"
fi

section "rollback (iPadOS)"
if [ -f "$IPSW" ]; then
  size=$(stat -c %s "$IPSW")
  if [ "$size" = "$IPSW_BYTES" ]; then ok "IPSW size $size"; else bad "IPSW size $size != $IPSW_BYTES"; fi
  if [ "$SKIP_IPSW_HASH" = 0 ]; then
    got=$(sha256sum "$IPSW" | awk '{print $1}')
    if [ "$got" = "$IPSW_SHA" ]; then ok "IPSW SHA-256 matches"; else bad "IPSW SHA-256 mismatch"; fi
  else
    warn "IPSW hash skipped by request"
  fi
else
  bad "missing IPSW: $IPSW"
fi
if command -v curl >/dev/null 2>&1; then
  signed=$(curl -fsSL --max-time 20 'https://api.ipsw.me/v4/device/iPad4,1?type=ipsw' 2>/dev/null \
    | python3 -c 'import sys,json; d=json.load(sys.stdin); print(next((str(f["signed"]).lower() for f in d["firmwares"] if f["version"]=="12.5.8" and f["buildid"]=="16H88"), "missing"))' 2>/dev/null || echo error)
  case "$signed" in
    true) ok "Apple signs iPadOS 12.5.8/16H88 (signed=True)" ;;
    false) bad "Apple no longer signs 12.5.8/16H88; normal idevicerestore rollback will fail" ;;
    *) warn "could not read Apple signing status ($signed)" ;;
  esac
fi
if command -v nix-shell >/dev/null 2>&1; then
  idr=$(timeout 60 nix-shell -p idevicerestore --run 'command -v idevicerestore' 2>/dev/null | tail -1)
  if [ -x "$idr" ]; then ok "idevicerestore available: $idr"; else warn "idevicerestore not resolved via nix-shell"; fi
else
  warn "nix-shell not found; idevicerestore rollback script may not work"
fi

section "host USB state"
ap=$(cat /sys/bus/usb/drivers_autoprobe 2>/dev/null || echo '?')
if [ "$ap" = 1 ]; then ok "drivers_autoprobe=1"; else bad "drivers_autoprobe=$ap; set it to 1 before installing"; fi
busy_orchard() {
  local pid rest p ancestors=" "
  p=$$
  while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do
    ancestors+="$p "
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done
  while read -r pid rest; do
    case "$ancestors" in
      *" $pid "*) continue ;;
    esac
    printf '%s %s\n' "$pid" "$rest"
  done < <(pgrep -af \
    '(^|/)(orchard|orchard-patched|orchard-disklog|orchard-stable\.sh)[[:space:]]+(launch|install)([[:space:]]|$)' \
    2>/dev/null)
}
orchard_busy=$(busy_orchard)
if [ "$ALLOW_ORCHARD_DISK" = 1 ]; then
  orchard_busy=$(printf '%s\n' "$orchard_busy" | grep -v 'orchard-disklog launch --disk' || true)
fi
if [ -n "$orchard_busy" ]; then
  bad "an Orchard launch/install process is already running; stop it first"
  printf '%s\n' "$orchard_busy" | head -5
else
  ok "no competing Orchard launch/install process"
fi

section "device"
if lsusb -d 05ac:1227 >/dev/null 2>&1; then
  ok "iPad in DFU (05ac:1227)"
elif lsusb -d 05ac:1281 >/dev/null 2>&1; then
  warn "iPad in Recovery (05ac:1281); power-cycle and enter DFU"
elif lsusb -d 05ac:1014 >/dev/null 2>&1; then
  warn "iPad running Linux (05ac:1014); power off and enter DFU"
else
  if [ "$ALLOW_NO_DEVICE" -eq 1 ]; then
    warn "no Apple USB device (allowed by --allow-no-device)"
  else
    bad "no Apple USB device; connect the iPad and enter DFU"
  fi
fi

section "summary"
printf 'PASS=%d WARN=%d FAIL=%d\n' "$PASS" "$WARN" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
  printf '\nRESULT: FAIL — fix the FAIL lines before any erase/install.\n'
  exit 1
fi
cat <<'EOF'

RESULT: PASS (warnings are informational).

Safe install path (two DFU stages; see docs/reference/INSTALL-INTERNAL-SAFE.md):
  1. Boot host-backed Linux, wipe only /dev/asp0n1, power off.
  2. Enter DFU; run through the pipeline, not the stage scripts:
       ALLOW_INTERNAL=1 ./pipeline/run.sh install
     The pipeline stops usbmuxd, applies the USB profile and runs the
     installer once; it never auto-retries.
Do not use the archived legacy full-reset helper
(archive/scripts/legacy/install-full-reset.sh) until its unverified RAM-payload
step is fixed and tested. Do not run scripts/core/ibss-install-pty.sh by hand
while the pipeline chain exists.
EOF
