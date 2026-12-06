#!/usr/bin/env bash
# DEBUG (read-only): disk images and their provenance. No automatic selection.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

DO_HASH=0
[ "${1:-}" = "--hash" ] && DO_HASH=1

debug_section "disk images"
debug_info "verified default: $(image_verified_path)"
debug_info "expected size:   $VERIFIED_IMAGE_BYTES bytes"
debug_info "sums file:       $VERIFIED_SUMS"

if [ -f "$(image_verified_path)" ]; then
  bytes=$(image_size "$(image_verified_path)")
  if [ "$bytes" = "$VERIFIED_IMAGE_BYTES" ]; then
    debug_ok "verified image present with the expected size"
  else
    debug_warn "verified image size is $bytes, expected $VERIFIED_IMAGE_BYTES"
  fi
else
  debug_fail "verified image is missing: $(image_verified_path)"
fi

echo
debug_info "known candidates:"
seen=""
while read -r img; do
  [ -n "$img" ] || continue
  case " $seen " in *" $img "*) continue ;; esac
  seen="$seen $img"
  if [ ! -f "$img" ]; then
    printf '  absent   %s\n' "$img"
    continue
  fi
  bytes=$(image_size "$img")
  printf '  present  %s (%s bytes)\n' "$img" "$bytes"
  expected=$(image_expected_sha256 "$img" || true)
  if [ -n "$expected" ]; then
    printf '           expected sha256=%s\n' "$expected"
    if [ "$DO_HASH" -eq 1 ]; then
      debug_info "hashing $img (slow)"
      got=$(sha256sum "$img" | awk '{print $1}')
      if [ "$got" = "$expected" ]; then
        printf '           actual   sha256=%s (OK)\n' "$got"
      else
        printf '           actual   sha256=%s (MISMATCH)\n' "$got"
      fi
    else
      printf '           pass --hash to compute the full digest\n'
    fi
  fi
  manifest=$(image_manifest_for "$img" || true)
  if [ -n "$manifest" ]; then
    printf '           manifest=%s\n' "$manifest"
  else
    printf '           manifest=absent\n'
  fi
done < <(image_candidates | sort -u)

echo
debug_info "low-memory images are intentionally not a fallback:"
lowmem="$ROOT/build/arch-distro/low-memory/ipad-work-arch-disk.img"
if [ -e "$lowmem" ]; then
  debug_warn "legacy low-memory image exists at $lowmem; do not select it silently"
else
  debug_info "no legacy low-memory image at $lowmem"
fi
