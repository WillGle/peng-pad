#!/usr/bin/env bash
# Shared helpers for the iPad A7 Linux runbook.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
if [[ -f /etc/udev/rules.d/70-orchard-installer.rules ]]; then
  export PATH="$HOME/.local/bin:$PATH"          # real Orchard; no proot
else
  export PATH="$ROOT/scripts/bin:$HOME/.local/bin:$PATH"  # proot fallback
fi

# gaster needs the same libusb the stable wrapper uses. Without this the
# hardware-check ibss route can fail with "gaster: tool exited with 127".
ORCHARD_LIBUSB=${ORCHARD_LIBUSB:-/nix/store/qfqamgswkdrm9klxw335dwcazlc5r2v9-libusb-1.0.29/lib}
if [[ -d "$ORCHARD_LIBUSB" ]]; then
  export LD_LIBRARY_PATH="$ORCHARD_LIBUSB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
INDEX=${ORCHARD_INDEX:-https://github.com/OrchardLinux/omarchy-a/releases/download/v0.4.8/index.toml}

say() { printf '\n== %s ==\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# Prints the matching iPad devices as TSV, one per line. Fails if none.
require_ipad() {
  local json ipad
  json=$(orchard devices --json 2>/dev/null || echo '{"devices":[]}')
  ipad=$(jq -r '
    .devices[]
    | select(((.product // "") | test("iPad"; "i"))
          or ((.model // "") | test("iPad"; "i"))
          or ((.board // "") | test("^j(71|72|73|85|86|87)$")))
    | [.mode, (.location // "-"), (.product // "-"), (.board // "-"), (.ecid // "-")] | @tsv
  ' <<<"$json")
  if [[ -z "$ipad" ]]; then
    orchard devices >&2 || true
    die "Không thấy iPad A7 (iPad4,1…iPad4,6) trên USB. Chỉ cắm iPhone 4 là không đủ; cần cắm đúng iPad."
  fi
  printf '%s\n' "$ipad"
}

make_secrets() {
  local dir="$ROOT/secrets"
  mkdir -p "$dir"
  chmod 700 "$dir"
  if [[ ! -s "$dir/password.txt" ]]; then
    if command -v openssl >/dev/null 2>&1; then
      openssl rand -base64 24 | tr -d '\n' > "$dir/password.txt"
    else
      head -c 32 /dev/urandom | base64 | tr -d '\n' > "$dir/password.txt"
    fi
    chmod 600 "$dir/password.txt"
  fi
  if [[ ! -s "$dir/pin.txt" ]]; then
    printf '%06d\n' "$(shuf -i 0-999999 -n 1)" > "$dir/pin.txt"
    chmod 600 "$dir/pin.txt"
  fi
  printf '%s\n' "$dir"
}

dfu_steps() {
  cat <<'EOF'
Tổ hợp DFU cho iPad Air 1 / iPad mini 2:
  1. Tắt iPad, cắm cáp USB dữ liệu (không dùng cáp USB-C → Lightning của Apple).
  2. Giữ Power 3 giây.
  3. Vẫn giữ Power, giữ thêm Home 10 giây.
  4. Thả Power, vẫn giữ Home thêm 5 giây.
  5. Màn hình đen hoàn toàn; máy tính thấy 05ac:1227.
Orchard sẽ in lại các bước và chờ bạn bấm. Không có cách phần mềm nào thay thế
đoạn nút này trên iPad stock: checkm8 là lỗi BootROM.
EOF
}
