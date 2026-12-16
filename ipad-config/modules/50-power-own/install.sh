#!/bin/sh
# 50-power-own: đo pin/nhiệt cho own hoàn toàn.
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list")
mkdir -p ~/bin
cat > ~/bin/power-log <<'EOF'
#!/bin/sh
upower -d | grep -E 'percentage|state|time|energy|rate' | head -n 20
cat /sys/class/power_supply/*/capacity 2>/dev/null
cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null
free -m | head -n 3
EOF
chmod +x ~/bin/power-log
echo "50-power-own OK: ~/bin/power-log"
