#!/bin/sh
# 30-browser-kiosk: browser software-render cho A7 (chưa GPU).
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list")
mkdir -p ~/.config/labwc ~/bin
cat > ~/bin/browser-kiosk <<'EOF'
#!/bin/sh
# firefox kiosk, ép software để không treo powervr
export MOZ_ENABLE_WAYLAND=1 LIBGL_ALWAYS_SOFTWARE=1 QT_QPA_PLATFORM=wayland
exec firefox --kiosk "${1:-about:blank}"
EOF
chmod +x ~/bin/browser-kiosk
cat > ~/.config/labwc/autostart-browser <<'EOF'
# module 30-browser-kiosk (comment out nếu chỉ thin-client)
# ~/bin/browser-kiosk about:blank &
EOF
chmod +x ~/.config/labwc/autostart-browser
echo "30-browser-kiosk OK: ~/bin/browser-kiosk https://example.com"
echo "  chromium alt: chromium --disable-gpu --kiosk URL"
