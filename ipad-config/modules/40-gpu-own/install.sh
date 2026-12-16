#!/bin/sh
# 40-gpu-own: tools exploit GPU PowerVR G6430. Chỉ import SAU probe xong.
# Không đổi session mặc định (vẫn pixman). gles2 bật tay khi test.
set -eu
sudo pacman -S --needed --noconfirm $(cat "$(dirname "$0")/packages.list") || true
mkdir -p ~/gpu-own ~/bin
cat > ~/bin/gpu-probe-run <<'EOF'
#!/bin/sh
set -x
uname -a
dmesg | grep -i -E 'powervr|drm|pvrsrvkm' | tail -n 50
ls -l /dev/dri/
vulkaninfo --summary 2>&1 | head -n 40
journalctl -t omarchy-gpu-probe -b --no-pager 2>&1 | tail -n 30
EOF
chmod +x ~/bin/gpu-probe-run
echo "40-gpu-own OK: ~/bin/gpu-probe-run"
echo "  test gles2: WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=/dev/dri/renderD128 labwc"
