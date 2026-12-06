#!/usr/bin/env bash
# Download the Omarchy A 0.4.8 artifacts into Orchard's SHA-256 file cache.
# Safe to run without a device. Re-running is a no-op for files already valid.
set -euo pipefail

CACHE_ROOT=${ORCHARD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/orchard}
FILES="$CACHE_ROOT/files"
mkdir -p "$FILES"

fetch() {
  local sha=$1 url=$2 name=$3 dest tmp
  dest="$FILES/$sha"
  if [[ -f "$dest" ]]; then
    if [[ "$(sha256sum "$dest" | awk '{print $1}')" == "$sha" ]]; then
      printf 'cached  %-28s %s\n' "$name" "$(du -h "$dest" | cut -f1)"
      return 0
    fi
    echo "corrupt cache entry, re-downloading: $dest" >&2
    rm -f "$dest"
  fi
  tmp="$dest.part.$$"
  rm -f "$tmp"
  printf 'fetch   %-28s ' "$name"
  curl -fL --retry 3 --connect-timeout 20 --progress-bar -o "$tmp" "$url"
  printf '%s  %s\n' "$sha" "$tmp" | sha256sum -c - >/dev/null
  mv -f "$tmp" "$dest"
  printf 'ok      %-28s %s\n' "$name" "$(du -h "$dest" | cut -f1)"
}

BASE=https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.8
ORCH=https://github.com/OrchardLinux/orchard/releases/download/v0.3.21

# Metadata (small)
fetch a5ef202f96c8f9440456b9d7d538c7f7714a6c6f97c29c4bba50781a8e5c3b78 "$BASE/release.toml" release.toml
fetch 4689330c221ce6c5ad41c56a688e088567084b8b08531abbe2fc7c23e4205ca0 "$BASE/index.toml" index.toml

# Root filesystem and its map
fetch 7ee2da426d345382c6ab54b4dfbff2131c23d79738a80319a524218e1f15105d "$BASE/root.blocks.zst" root.blocks.zst
fetch 212b7aca029d75f45caafc164e50d56bddc28d662ac78efbd6d836c41549d331 "$BASE/root.map.json" root.map.json
fetch 1da3abfb0323b5bd0bf7f13cb8148133198dc690d7cbe840af4eb8ad61739201 "$BASE/logo.bin" logo.bin

# Boot and install tooling
fetch 5243c6c6d35b1711e372130db6e2bdd9f282b0e66504c72f6f78bf4355aae4a0 "$ORCH/pongo.bin" pongo.bin
fetch 83b7c4c28485171189b0fdae432c762c51f8fc14c1593c0284e91dc3356af590 "$ORCH/m1n1.bin" m1n1.bin
fetch bcce3afdcaffb21939ccfd841ac733df614be65ad76b297ebcbd8a2fea6b87fa "$ORCH/install-tools.tar.gz" install-tools.tar.gz
fetch 56649f0758c81d37020f90c70fe3f9b3d09d3d28ea00598e724581d586e9c10c "$ORCH/board-data.tar.gz" board-data.tar.gz

# Platform layer for A7 (apple-4k)
fetch 3ad90fda3850839992aec407b6ac3c2f7ae75fe062a16d2d53933c22a235d498 "$ORCH/platform-apple-4k.tar.gz" platform-apple-4k.tar.gz

echo
echo "cache: $CACHE_ROOT"
orchard cache 2>/dev/null | head -3 || true
