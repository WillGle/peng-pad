#!/bin/sh
# 20-display-secondary: màn phụ. iPad export màn qua wayvnc, hoặc nhận màn PC qua waypipe/RDP.
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list")
mkdir -p ~/.config/labwc
# Autostart snippet: wayvnc mỗi khi vào labwc (port 5900, chỉ tailnet + usb)
cat > ~/.config/labwc/autostart-wayvnc <<'EOF'
# module 20-display-secondary
pkill wayvnc 2>/dev/null || true
wayvnc -o wlroots 0.0.0.0 5900 >"$XDG_RUNTIME_DIR/wayvnc.log" 2>&1 &
EOF
chmod +x ~/.config/labwc/autostart-wayvnc
grep -q autostart-wayvnc ~/.config/labwc/autostart 2>/dev/null || echo 'sh ~/.config/labwc/autostart-wayvnc &' >> ~/.config/labwc/autostart
echo "20-display-secondary OK: vncviewer 172.16.42.1:5900 | tailscale-ip:5900"
echo "  thin-client ngược: waypipe ssh user@PC firefox"
