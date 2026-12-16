# Luồng cài Arch custom vĩnh viễn + thông port cho agent (cable + Tailscale) — để exploit GPU

Mục tiêu: 1 lần cắm dây exploit, sau đó agent tự SSH được qua cable và qua Tailscale/WiFi để làm GPU own, không cần người ôm máy.

## A. Image Arch low-resource (build 1 lần trên host, không cần máy)

Base: `build/arch-distro/out/root-v3.ext4` + `ipad-work-arch-disk-v3.img` (đã có SHA `SHA256SUMS-v3`).

Bắt buộc có trong rootfs trước khi cài NAND:
- `openssh sudo tmux mosquitto? không`: `openssh`, `sudo`, `tmux`, `tailscale`, `networkmanager`, `seatd`, `labwc`, `foot`, `wvkbd`, `mesa`, `vulkan`, `powervr fw`
- user `tablet` + `secrets/password.txt`, `sudoers.d/tablet NOPASSWD` khi provisioning (sau own khóa lại)
- `authorized_keys` của agent: `/home/tablet/.ssh/authorized_keys` (mode 600, owner tablet)
- USB net cố định: `10-usb0.network` → `172.16.42.1/30`, `serial-getty@ttyGS0` enable
- SSH cố định: `/etc/ssh/sshd_config` `PasswordAuthentication no` sau khi key ok, `PubkeyAuthentication yes`, port 22
- Tailscale: `systemctl enable tailscaled`, `tailscale up --authkey=$TS_KEY --hostname=peng-pad --ssh` chạy lần đầu qua cable
- GPU probe giữ nguyên: `omarchy-gpu-probe`, `arch-ipad-login-session` (pixman default, gles2 khi `GPU-PROBE PASS`), `LIBGL_ALWAYS_SOFTWARE=1` fallback
- hostname `peng-pad`, `/boot/loader/entries/*.conf` PARTUUID đúng `e0ce46c1-...` (check `manifest.json`)

QEMU check trước khi ra máy thật: multi-user, SSH fake-link, `systemctl --failed=0`.

## B. Cài vĩnh viễn vào NAND (1 lần, cần DFU + ERASE)

Vì Arch chưa có `index.toml` như Omarchy, dùng đường thay-root (không cần build index):

1. Cold DFU từ tắt máy, `./pipeline/run.sh --new-run --mode disk --from 10-dfu` → `PWND → 1014 → SSH` (S1). Countdown `0/1/6/7`.
2. Boot RAM payload để mổ NAND an toàn:
```sh
./scripts/orchard-stable.sh run hardware-check --device j71 --ibss --wait 300 --busy-cpu --log logs/ram-recovery.log
./scripts/orchard-stable.sh exec --host 172.16.42.1 --ram -- uname -a
```
3. Thay root (giữ kernel/DTB/m1n1/firmware của Orchard):
```sh
guest_ssh 'blockdev --setrw /dev/asp0n1 && mount -t ext4 /dev/asp0n1p2 /mnt/root'
# từ host đẩy root-v3.ext4:
# sudo dd if=build/arch-distro/out/root-v3.ext4 of=/dev/nbdXp2 bs=4M status=progress
# hoặc rsync qua SSH sau mount, rồi:
guest_ssh 'e2fsck -fn /dev/asp0n1p2; PARTUUID=$(blkid -o value -s PARTUUID /dev/asp0n1p2); sed -i "s/PARTUUID=[^ ]*/PARTUUID=$PARTUUID/" /mnt/root/boot/loader/entries/*.conf || true; umount /mnt/root'
```
Hoặc nếu đã có Omarchy trong NAND: mount `asp0n1p2` và rsync đè Arch lên, giữ `/boot` (kernel/initrd/DTB Orchard nguyên).
4. Verify: `./pipeline/run.sh install --from 80-boot-installed` (DFU + `launch --ibss` hệ đã cài) → chờ `1014` + SSH, root `/dev/asp0n1p2`, `VERIFY_OK=1`.
5. Từ đây file OS nằm vĩnh viễn trong máy. Lần bật sau vẫn cần cắm 1 lần để `checkm8 → iBSS → m1n1`, boot xong rút dây dùng độc lập.

An toàn: pin ≥40% + sạc tường 12W, giữ IPSW + `idevicerestore-reset.sh`, `ALLOW_INTERNAL=1` + gõ `ERASE`, 1 try 1 log, fail là `Ctrl-C` + cold DFU.

## C. Thông port cho agent — 2 đường song song

### C1. Cable (luôn có khi exploit, độ trễ thấp)
Host NCM `172.16.42.2/30` ↔ iPad `172.16.42.1/30`, MTU 1500, driver `cdc_ncm`:
```sh
# host (pipeline tự làm ở 30-guest-verify, làm tay khi debug):
ifc=$(./debug/net.sh | grep -o 'en.*\|usb.*' | head -1)
sudo ip addr add 172.16.42.2/30 dev $ifc
sudo ip link set $ifc up
ping -c1 -W1 172.16.42.1
ssh -F /dev/null -i ~/.cache/orchard/private/ssh/id_ed25519 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no tablet@172.16.42.1 'uname -a; findmnt -rn -o SOURCE /'
```
Agent dùng key riêng (không dùng key orchard ephemeral):
```sh
ssh -i agent-peng-pad.key -o StrictHostKeyChecking=no tablet@172.16.42.1
```
Mất NCM (ngủ, rút): tap Home/màn hình, giữ cáp, `ncm_wait 90` + `guest_wait 120`.

### C2. Tailscale qua WiFi (để rút dây vẫn SSH được, agent tiếp tục GPU)
Provision 1 lần qua cable:
```sh
ssh tablet@172.16.42.1 'nmcli d wifi list; nmcli d wifi connect "SSID" password "PASS"'
ssh tablet@172.16.42.1 'sudo tailscale up --authkey=tskey-auth-XXX --hostname=peng-pad --ssh; tailscale status; tailscale ip -4'
# host/agent:
tailscale status | grep peng-pad
ssh tablet@100.x.y.z 'uname -a'
```
Lockdown sau khi key ok:
- `tailscale up --ssh --advertise-tags=tag:lab` + ACL chỉ agent ssh:22
- trên máy: `PasswordAuthentication no`, chỉ key agent + key dự phòng, `sudo` cần pw (đổi khỏi `secrets/password.txt` default)
- `systemctl enable sshd tailscaled NetworkManager seatd`
- đặt `Hostname=peng-pad`, `tailscale set --hostname=peng-pad` persistent sau reboot

Từ đây agent có 2 path: `172.16.42.1` (cable, khi boot) và `100.x` (tailscale, khi đã vào desktop + WiFi). Mất WiFi vẫn còn cable, mất cable vẫn còn tailscale nếu máy còn pin.

## D. Agent tiếp tục exploit GPU own (sau khi SSH thông)

Chạy headless, không cần màn:
```sh
ssh tablet@TAILNET 'dmesg | grep -i -E "powervr|drm|z2|tristar|asp"; ls -l /dev/dri/; vulkaninfo --summary; glxinfo -B'
ssh tablet@TAILNET 'cat /proc/cmdline; lsmod; journalctl -t omarchy-gpu-probe -b; cat ~/.local/state/omarchy/gpu-* 2>/dev/null'
ssh tablet@TAILNET 'WLR_RENDERER=pixman labwc -v; upower -d; cat /sys/class/power_supply/*/capacity /sys/class/thermal/thermal_zone*/temp'
```
Vòng lặp: `pixman baseline (stable, nhiều CPU) ↔ gles2/Zink experimental (ít CPU, nhiều RAM, boot ~2p, chưa 3/3)` — đo `fps/timestamp 16-17ms`, `RAM<300M idle`, `CPU idle>95%`, `% pin/giờ`, temp. Mọi lần đổi driver là 1 try + 1 log + cold boot.

Mất cả 2 đường: người cầm máy tap Home, check `1014`, `ping 172.16.42.1`, `tailscale status`, cold DFU lại từ off.
