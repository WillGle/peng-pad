#!/usr/bin/env bash
# Dual-boot install: keep iPadOS, resize APFS with checkra1n, install Omarchy A beside it.
# This path needs taps in the Resize APFS app on the iPad, so it is not fully headless.
set -euo pipefail
source "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

assume_yes=0
size=${ORCHARD_SPLIT_GB:-9}
for arg in "$@"; do
  case "$arg" in
    --yes|-y) assume_yes=1 ;;
    --size) shift; size=${1:?missing GB};;
    --size=*) size=${arg#*=};;
    -h|--help) echo "Usage: $0 [--yes] [--size GB]"; exit 0 ;;
    *) die "unknown option: $arg" ;;
  esac
done

say "connected iPad"
require_ipad

say "WARNING"
cat <<EOF
Giữ iPadOS và tạo phân vùng Linux ${size} GiB bên cạnh.
APFS sẽ bị thu nhỏ; nên backup dữ liệu iPad trước.
Cần thao tác trong app Resize APFS trên iPad (unlock, chọn size, chờ verified).
EOF
if [[ "$assume_yes" -ne 1 ]]; then
  read -r -p "Gõ chính xác 'RESIZE' để tiếp tục: " answer
  [[ "$answer" == "RESIZE" ]] || die "aborted"
fi

secrets=$(make_secrets)
say "secrets"
echo "password: $secrets/password.txt"
echo "PIN:      $secrets/pin.txt"

dfu_steps

say "step 1/3: boot iPadOS with checkra1n and open Resize APFS"
echo "iOS 12.5.8 dùng checkra1n (không phải palera1n/Dopamine)."
orchard resize --checkra1n

cat <<EOF

Trên iPad:
  - Mở khoá máy.
  - App Resize APFS tự mở (nếu không, mở trong 20 giây).
  - Chọn Adjust size, nhập ${size} GB cho Linux, xác nhận.
  - Chờ "Completed and verified", KHÔNG restart máy giữa chừng.
Khi xong, quay lại terminal và Enter để cài.
EOF
read -r -p "Enter khi Resize APFS đã xong..." _

say "step 2/3: install Omarchy A beside iPadOS"
mkdir -p "$ROOT/logs"
log="$ROOT/logs/install-$(date +%Y%m%d-%H%M%S).log"
echo "log: $log"
orchard install "$INDEX" \
  --split "$size" --yes --ssh \
  --password-file "$secrets/password.txt" \
  --pin-file "$secrets/pin.txt" \
  --log "$log"

say "step 3/3: boot the installed Linux"
orchard launch

say "done"
cat <<EOF
SSH: ssh tablet@172.16.42.1
Mật khẩu: $(cat "$secrets/password.txt")
Boot lại: cắm USB → DFU → orchard launch
Muốn quay lại iPadOS: khởi động bình thường (không giữ nút) hoặc orchard recovery auto-boot on.
EOF
