#!/usr/bin/env bash
# UNVERIFIED full-reset helper. Kept for reference only.
#
# Audit 2026-12-05 found this path has never completed on this iPad:
#   - logs/ibss-auto-install.log failed at step 1 with "gaster: exit 127";
#   - the hardware-check RAM payload does not provide sfdisk/blockdev;
#   - it did not preflight the release index or the Orchard USB-access wrapper.
# Use the safe two-stage path in docs/reference/INSTALL-INTERNAL-SAFE.md instead:
#   stage 1: boot host-backed Linux, wipe /dev/asp0n1 from the guest;
#   stage 2: DFU + scripts/core/ibss-install-pty.sh.
set -euo pipefail
source "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/lib.sh"

assume_yes=0
for arg in "$@"; do
  case "$arg" in
    --yes|-y) assume_yes=1 ;;
    -h|--help) echo "Usage: ALLOW_UNVERIFIED_FULL_RESET=1 $0 [--yes]"; exit 0 ;;
    *) die "unknown option: $arg" ;;
  esac
done

if [ "${ALLOW_UNVERIFIED_FULL_RESET:-0}" != 1 ]; then
  cat <<'EOF'
REFUSING: this full-reset script is NOT hardware-verified.

Known problems (2026-12-05 audit):
  - the only recorded run failed before erasing: gaster exit 127;
  - the RAM payload lacks sfdisk/blockdev needed by step 2;
  - it does not preflight the release index or USB access.

Use docs/reference/INSTALL-INTERNAL-SAFE.md:
  1. boot host-backed Linux and wipe /dev/asp0n1 from the guest;
  2. power off, enter DFU, run scripts/core/ibss-install-pty.sh.

Set ALLOW_UNVERIFIED_FULL_RESET=1 only after fixing and testing every step.
EOF
  exit 2
fi

say "connected iPad"
ipad=$(require_ipad)
board=$(printf '%s\n' "$ipad" | awk -F '\t' 'NR==1 {print $4}')
if [[ -z "$board" || "$board" == "-" ]]; then
  board=""
fi
printf 'board: %s\n' "${board:-unknown} (run will use apple-4k)"

say "WARNING"
cat <<'EOF'
Thao tác này XOÁ iPadOS và toàn bộ dữ liệu trên iPad, rồi cài Linux lên toàn đĩa.
Sau khi xong, mỗi lần khởi động nguội cần cắm máy tính + vào DFU + chạy orchard launch.
Apple vẫn đang ký iOS 12.5.8 cho iPad4,x, nên có thể restore lại bằng IPSW nếu cần.
EOF
if [[ "$assume_yes" -ne 1 ]]; then
  read -r -p "Gõ chính xác 'ERASE' để tiếp tục: " answer
  [[ "$answer" == "ERASE" ]] || die "aborted"
fi

secrets=$(make_secrets)
say "secrets"
echo "password: $secrets/password.txt"
echo "PIN:      $secrets/pin.txt"
echo "Hai file này dùng để đăng nhập Linux sau khi cài; giữ lại."

dfu_steps

say "step 0/4: enter DFU (waits for the button sequence)"
mode=$(printf '%s\n' "$ipad" | awk -F '\t' 'NR==1 {print $1}')
if [[ "$mode" == "dfu" ]]; then
  echo "iPad đã ở DFU; bỏ qua bước bấm nút."
elif ! orchard dfu enter --wait 0; then
  echo "DFU helper không hoàn tất; kiểm tra lại thiết bị ở DFU."
  orchard devices --mode dfu || die "iPad is not in DFU"
fi

say "step 1/4: boot RAM Linux (hardware-check)"
if [[ -n "$board" ]]; then
  orchard run hardware-check --device "$board" --ibss --wait 300 --busy-cpu
else
  orchard run hardware-check --platform apple-4k --ibss --wait 300 --busy-cpu
fi

say "step 2/4: verify A7 storage and erase iPadOS partitions"
orchard exec -- sh -c '
  set -e
  echo "--- /proc/partitions"
  cat /proc/partitions
  test -b /dev/asp0n1
  echo "--- setrw + delete GPT partitions on asp0n1"
  blockdev --setrw /dev/asp0n1
  sfdisk --delete /dev/asp0n1
  echo "--- after"
  sfdisk -l /dev/asp0n1
'

say "step 3/4: install Omarchy A to the whole disk"
mkdir -p "$ROOT/logs"
log="$ROOT/logs/install-$(date +%Y%m%d-%H%M%S).log"
echo "log: $log"
orchard install "$INDEX" \
  --no-split --yes --ssh --wait 3600 --busy-cpu --ibss \
  --password-file "$secrets/password.txt" \
  --pin-file "$secrets/pin.txt" \
  --log "$log"

say "step 4/4: boot the installed Linux"
echo "Nếu máy đang ở DFU, orchard launch --ibss sẽ boot entry mặc định."
orchard launch --ibss

say "done"
cat <<EOF
Nếu SSH chưa tự kết nối:
  ssh tablet@172.16.42.1
Mật khẩu: $(cat "$secrets/password.txt")
Lần boot sau: cắm USB → DFU → orchard launch
EOF
