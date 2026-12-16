#!/usr/bin/env bash
# Preflight for the iPad A7 Linux install. Read-only: makes no changes.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
if [[ -f /etc/udev/rules.d/70-orchard-installer.rules ]]; then
  export PATH="$HOME/.local/bin:$PATH"          # real Orchard; no proot
else
  export PATH="$ROOT/scripts/bin:$HOME/.local/bin:$PATH"  # proot fallback
fi
EXPECTED_IPSW_SHA=8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3
IPSW="$ROOT/iPad_64bit_12.5.8_16H88_Restore.ipsw"

say() { printf '\n== %s ==\n' "$*"; }

say "host"
uname -a
printf 'orchard: '; orchard --version 2>/dev/null || echo MISSING
printf 'usbmuxd: '; command -v usbmuxd || echo MISSING
printf 'jq: '; command -v jq || echo MISSING

say "orchard doctor"
orchard doctor || true

say "connected USB devices"
orchard devices || true

say "iPad A7 detection"
json=$(orchard devices --json 2>/dev/null || echo '{"devices":[]}')
mapfile -t ipads < <(jq -r '
  .devices[]
  | select(((.product // "") | test("iPad"; "i"))
        or ((.model // "") | test("iPad"; "i"))
        or ((.board // "") | test("^j(71|72|73|85|86|87)$")))
  | [.mode, (.location // "-"), (.product // "-"), (.board // "-"), (.ecid // "-")] | @tsv
' <<<"$json")
if ((${#ipads[@]})); then
  printf 'FOUND iPad:\n'
  printf '  mode\tlocation\tproduct\tboard\tecid\n'
  printf '  %s\n' "${ipads[@]}"
else
  printf 'NO iPad A7 on USB. Only these devices are visible:\n'
  jq -r '.devices[] | "  \(.mode) \(.location // "-") \(.product // "-") \(.udid // "-")"' <<<"$json"
  printf '\nCần cắm iPad Air 1 / iPad mini 2 bằng cáp Lightning dữ liệu.\n'
fi

say "local IPSW"
if [[ -f "$IPSW" ]]; then
  actual=$(sha256sum "$IPSW" | awk '{print $1}')
  printf 'file:   %s\n' "$IPSW"
  printf 'sha256: %s\n' "$actual"
  if [[ "$actual" == "$EXPECTED_IPSW_SHA" ]]; then
    echo "OK: khớp SHA-256 Apple/ipsw.me"
  else
    echo "WARN: KHÔNG khớp SHA-256 mong đợi ($EXPECTED_IPSW_SHA)" >&2
  fi
else
  echo "MISSING: $IPSW" >&2
fi

say "Apple signing (12.5.8)"
curl -fsSL 'https://api.ipsw.me/v4/device/iPad4,1?type=ipsw' 2>/dev/null \
  | jq -r '.firmwares[] | select(.version=="12.5.8") | "signed=\(.signed) build=\(.buildid)"' \
  || echo "Không kiểm tra được (offline?)"

say "next"
cat <<'EOF'
- Nếu chưa thấy iPad: cắm cáp USB dữ liệu, mở khoá iPad, bấm Trust.
- Full reset: ./scripts/legacy/install-full-reset.sh --yes
- Dual boot:  ./scripts/legacy/install-dual-boot.sh --yes
- Tải trước artifact: ./scripts/image/fetch-cache.sh
EOF
