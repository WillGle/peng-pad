#!/usr/bin/env bash
# Wait until an Apple device in DFU mode (05ac:1227) appears, and say so.
# Run this in a terminal before doing the button sequence.
set -euo pipefail
limit=${1:-300}
echo "Đang chờ iPad ở DFU (05ac:1227) trong tối đa ${limit}s..."
echo "Làm tổ hợp nút; script sẽ báo 'DFU OK' khi máy tính nhận."
for i in $(seq 1 "$limit"); do
  found=0
  for d in /sys/bus/usb/devices/*; do
    if [[ "$(cat "$d/idVendor" 2>/dev/null || true)" == "05ac" && \
          "$(cat "$d/idProduct" 2>/dev/null || true)" == "1227" ]]; then
      found=1
      break
    fi
  done
  if [[ "$found" == "1" ]]; then
    printf '\a\nDFU OK sau %ss — thả Home ra.\n' "$i"
    exit 0
  fi
  if (( i % 5 == 0 )); then printf '.'; fi
  sleep 1
done
echo
echo "Hết ${limit} giây, chưa thấy DFU. Thử lại: màn hình phải đen hoàn toàn." >&2
exit 1
