#!/usr/bin/env bash
# DEBUG (read-only): stage map plus the read-only boot preflight.
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib.sh
. "$HERE/lib.sh"

debug_section "stage map"
for i in "${!PIPELINE_STAGES[@]}"; do
  printf '  %-7s %-18s debugs with %s\n' \
    "${PIPELINE_WORKFLOWS[$i]}" "${PIPELINE_STAGES[$i]}" "${PIPELINE_DEBUG[$i]}"
done

mode=${MODE:-reference}
profile=${PROFILE:-baseline}
image=${IMAGE:-}
if checkpoint_load; then
  mode=${CP_MODE:-$mode}
  profile=${CP_PROFILE:-$profile}
  image=${CP_IMAGE:-$image}
fi
[ "$mode" = "disk" ] && [ -z "$image" ] && image=$(image_verified_path)

debug_section "read-only boot preflight"
MODE="$mode" PROFILE="$profile" IMAGE="$image" PREFLIGHT_CONTEXT=standalone \
  "$ROOT/scripts/core/preflight-ipad-boot.sh"
