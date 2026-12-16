#!/usr/bin/env bash
# Run as root on the installed system after password recovery.
# Installs the remote-work client tools and verifies Wi-Fi/network state.
set -uo pipefail

say() { printf '\n== %s ==\n' "$*"; }

say "identity"
id
passwd -S tablet 2>&1 || true

say "polkit rule"
ls -l /etc/polkit-1/rules.d/61-tablet-network.rules 2>&1 || true
cat /etc/polkit-1/rules.d/61-tablet-network.rules 2>/dev/null || true

say "network"
ip route 2>&1
cat /etc/resolv.conf 2>&1
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>&1 || true

say "package sync"
pacman -Sy --noconfirm 2>&1 | tail -20 || echo "WARN: pacman -Sy failed"

say "remote-work packages"
if pacman -S --needed --noconfirm openssh tmux mosh 2>&1 | tail -30; then
  echo "packages installed"
else
  echo "WARN: package install failed"
fi

say "tools"
for t in ssh tmux mosh; do
  printf '%-8s ' "$t"
  command -v "$t" || echo "missing"
done
ssh -V 2>&1 || true
tmux -V 2>&1 || true
mosh --version 2>&1 | head -1 || true

say "https check"
curl -sI --max-time 12 https://github.com 2>&1 | head -3 || echo "curl failed"

say "done"
