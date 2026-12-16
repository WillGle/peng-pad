#!/bin/sh
# 10-net-agent: SSH cable + Tailscale cho agent. Chạy sau 00.
# Cần TS_AUTHKEY env lần đầu. Idempotent.
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list")
sudo systemctl enable --now sshd NetworkManager tailscaled
# USB NCM cố định đã có từ image (10-usb0.network 172.16.42.1/30). Chỉ đảm bảo up:
ip addr show usb0 2>/dev/null | grep -q '172.16.42.1' || echo "note: check 10-usb0.network, reboot if needed"
# Tailscale lần đầu (có WiFi trước qua nmcli):
if [ -n "${TS_AUTHKEY:-}" ]; then
  sudo tailscale up --authkey="$TS_AUTHKEY" --hostname=peng-pad --ssh
fi
tailscale status || true
echo "10-net-agent OK: cable ssh tablet@172.16.42.1 | tailscale ssh tablet@peng-pad"
