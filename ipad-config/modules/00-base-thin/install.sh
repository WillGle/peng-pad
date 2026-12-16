#!/bin/sh
# 00-base-thin: thin-client gốc, giữ nhẹ cho agent own sâu.
# Chạy trên iPad qua SSH cable sau khi boot. Idempotent.
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list")
systemctl --user enable --now seatd 2>/dev/null || sudo systemctl enable --now seatd
echo "00-base-thin OK"
