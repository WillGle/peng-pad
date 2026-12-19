#!/usr/bin/env bash
# Static repo checks. No hardware, no network, no USB.
# Verifies the reorg: stage manifest, script index, doc links,
# image default, and that binaries/secrets stay untracked.
#
#   ./tests/check_static.sh
set -uo pipefail
HERE=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); printf 'ok - %s\n' "$1"; }
not_ok() { FAIL=$((FAIL+1)); printf 'not ok - %s\n' "$1"; [ $# -gt 1 ] && printf '%s\n' "$2" | sed 's/^/#   /'; }

# 1. Stage manifest: every row names a real stage script and debug script.
rows=0
while IFS=$'\t' read -r workflow name script _desc debug _rest; do
  case "$workflow" in ''|'#'*) continue ;; esac
  rows=$((rows+1))
  [ -f "$ROOT/pipeline/stages/$script" ] \
    && ok "stage $name script $script exists" \
    || not_ok "stage $name script $script missing" "$ROOT/pipeline/stages/$script"
  [ -f "$ROOT/$debug" ] \
    && ok "stage $name debug $debug exists" \
    || not_ok "stage $name debug $debug missing" "$ROOT/$debug"
done < "$ROOT/pipeline/stages.tsv"
[ "$rows" -eq 10 ] && ok "stages.tsv has 10 rows" || not_ok "stages.tsv has $rows rows, want 10"

# 2. Script index: every helper is named in scripts/README.md.
missing=0
for f in $(find "$ROOT"/scripts -maxdepth 2 -name '*.sh' -o -maxdepth 2 -name '*.py'); do
  base=$(basename "$f")
  if grep -qF "$base" "$ROOT/scripts/README.md"; then
    : # listed
  else
    not_ok "scripts/README.md missing entry" "$base"
    missing=1
  fi
done
[ "$missing" -eq 0 ] && ok "scripts/README.md lists every active helper"
[ -f "$ROOT/archive/README.md" ] && [ ! -e "$ROOT/scripts/legacy" ] && [ ! -e "$ROOT/scripts/hardware" ] && [ ! -e "$ROOT/scripts/bin" ] \
  && ok "surplus tools are archived out of active scripts/" \
  || not_ok "surplus tools are not cleanly archived"
grep -qF 'archive/' "$ROOT/scripts/README.md" \
  && ok "scripts/README.md points to archive/" \
  || not_ok "scripts/README.md missing archive/ pointer"

# 3. Doc links: every relative *.md link resolves (history excluded by design).
bad_links=0
while IFS= read -r md; do
  dir=$(dirname "$md")
  while IFS= read -r link; do
    case "$link" in http://*|https://*|mailto:*|'#'*) continue ;; esac
    target=${link%%#*}
    [ -n "$target" ] || continue
    if [ ! -f "$dir/$target" ]; then
      not_ok "broken doc link" "$md -> $target"
      bad_links=1
    fi
  done < <(grep -oE '\]\([^)]*\.md[^)]*\)' "$md" 2>/dev/null | sed -E 's/^\]\((.*)\)$/\1/')
done < <(find "$ROOT" -maxdepth 1 -name '*.md'; echo "$ROOT/docs/README.md" "$ROOT/docs"/AGENT-PROMPT-IPAD-BOOT.md "$ROOT/docs"/reference/ARCH-DISTRO.md "$ROOT/docs"/reference/BOOT-CHAIN.md "$ROOT/docs"/reference/DEVICE.md "$ROOT/docs"/reference/DFU-TO-OS.md "$ROOT/docs"/reference/INSTALL-INTERNAL-SAFE.md "$ROOT/docs"/reference/ROLLBACK-IPADOS.md "$ROOT/docs"/reference/TEST-PLAN.md "$ROOT/docs"/reference/STORAGE.md "$ROOT/docs"/plans/PENG-PAD-FOLLOW-20261216.md; echo "$ROOT/pipeline/README.md" "$ROOT/debug/README.md" "$ROOT/scripts/README.md" "$ROOT/ipad-config/README.md" "$ROOT/docs/history/README.md")
[ "$bad_links" -eq 0 ] && ok "all current doc links resolve"

# 4. Image default lives inside the repo.
grep -qF '$ROOT/build' "$ROOT/lib/image.sh" \
  && ok "lib/image.sh defaults to repo build/" \
  || not_ok "lib/image.sh default is not repo-relative"
grep -qF 'OUT=${OUT:-$ROOT/build/arch-distro/out}' "$ROOT/scripts/core/preflight-ipad-boot.sh" \
  && ok "boot preflight defaults to repo build/" \
  || not_ok "boot preflight default is not repo-relative"
sum=$(IMAGE="$ROOT/build/arch-distro/out/ipad-work-arch-disk-v3.img" bash -c '
  ROOT=$1
  . "$ROOT/lib/image.sh"
  image_expected_sha256 "$ROOT/build/arch-distro/out/ipad-work-arch-disk-v3.img"
' _ "$ROOT" 2>/dev/null || true)
[ "$sum" = "1b50ea84845440ce7b90bedff8e2b78e6b2d606b80b5e7f35dfa5b1beac41f06" ] &&
  ok "image_expected_sha256 matches sums entries from the old build path" ||
  not_ok "image_expected_sha256 did not match SHA256SUMS-v3" "$sum"

# 5. Binaries and secrets stay out of git.
tracked=$(git -C "$ROOT" ls-files -- '*.ipsw' '*.img' '*.ext4' 2>/dev/null)
[ -z "$tracked" ] && ok "no disk images tracked by git" || not_ok "tracked images" "$tracked"
secrets=$(git -C "$ROOT" ls-files -- 'secrets' 2>/dev/null)
[ -z "$secrets" ] && ok "secrets/ untracked" || not_ok "secrets tracked" "$secrets"

# 6. Stage map renders without hardware.
if timeout 30 "$ROOT/pipeline/run.sh" --list >/dev/null 2>&1; then
  ok "pipeline/run.sh --list works without hardware"
else
  not_ok "pipeline/run.sh --list failed without hardware"
fi

printf '\n# pass=%d fail=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
