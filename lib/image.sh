#!/usr/bin/env bash
# Shared image-path helpers. Read-only: locates and describes disk images.
# Expects ROOT to point at the repository root.
#
# The only default disk image is the verified v3 build that was actually
# booted on the iPad. There is deliberately no low-memory fallback: silently
# booting a different image invalidates the run.

# Default to build/ inside this repo. Older checkpoints used a sibling
# ../build directory from before the rename; fall back to it only when the
# repo copy is missing and the old path exists.
if [ -z "${LAB_BUILD:-}" ]; then
  if [ -f "$ROOT/build/arch-distro/out/ipad-work-arch-disk-v3.img" ]; then
    LAB_BUILD="$ROOT/build"
  else
    LAB_BUILD="$(dirname "$ROOT")/build"
  fi
fi
VERIFIED_IMAGE=${VERIFIED_IMAGE:-$LAB_BUILD/arch-distro/out/ipad-work-arch-disk-v3.img}
VERIFIED_SUMS=${VERIFIED_SUMS:-$LAB_BUILD/arch-distro/out/SHA256SUMS-v3}
VERIFIED_IMAGE_BYTES=32000000000

# image_verified_path : the canonical image path, whether or not it exists.
image_verified_path() {
  printf '%s\n' "$VERIFIED_IMAGE"
}

# image_default : the only path disk mode may select without an explicit
# IMAGE. Returns nonzero when the verified image is absent, but still prints
# the canonical path so the caller's error names the missing asset.
image_default() {
  printf '%s\n' "$VERIFIED_IMAGE"
  [ -f "$VERIFIED_IMAGE" ]
}

# image_candidates : known images for read-only inspection. This is not an
# automatic selection order; image_default never uses it.
image_candidates() {
  [ -n "${IMAGE:-}" ] && printf '%s\n' "$IMAGE"
  printf '%s\n' \
    "$VERIFIED_IMAGE" \
    "$LAB_BUILD/arch-distro/out/releases/dev-20261205-ipad-work-arch3-offline/ipad-work-arch-disk.img" \
    "$ROOT/build/arch-distro/ipad-work-arch-v3-rebuilt.img" \
    "$ROOT/build/tablet/ipad-work-tablet.img"
}

image_manifest_for() {
  local img=$1 dir
  dir=$(dirname "$img")
  [ -f "$dir/manifest.json" ] && printf '%s\n' "$dir/manifest.json"
}

image_sums_for() {
  local img=$1
  case "$img" in
    */ipad-work-arch-disk-v3.img) [ -f "$VERIFIED_SUMS" ] && printf '%s\n' "$VERIFIED_SUMS" ;;
    *) image_manifest_for "$img" >/dev/null 2>&1 || true ;;
  esac
}

# image_expected_sha256 <image> : print the expected digest from a known
# SHA256SUMS file, or nothing.
image_expected_sha256() {
  local img=$1 sums
  sums=$(image_sums_for "$img") || return 1
  [ -n "$sums" ] || return 1
  awk -v path="$img" -v base="$(basename "$img")" '
    $2 == path { print $1; found = 1; exit }
    {
      n = split($2, parts, "/")
      if (parts[n] == base && fallback == "") fallback = $1
    }
    END { if (!found && fallback != "") print fallback }
  ' "$sums"
}

image_size() {
  stat -c %s "$1" 2>/dev/null || echo 0
}
