# Future plan: persistent Arch install and remote agent access

Status: future plan; not part of the current boot-fix step.

## Goal

After one cable-based exploit boot, let the agent SSH to the iPad over USB and optionally Wi-Fi/Tailscale, so hardware work does not need an operator holding the cable after boot.

## Image requirements

Base: `build/arch-distro/out/root-v3.ext4` and `ipad-work-arch-disk-v3.img`.

Before installing to NAND, the image should include:

- `openssh`, `sudo`, `tmux`, `networkmanager`, `seatd`, `labwc`, `foot`, `wvkbd`, `mesa`, `vulkan`, and GPU firmware.
- User `tablet`; password from `secrets/password.txt`; temporary NOPASSWD sudo during provisioning, tightened afterward.
- Agent SSH public key in `/home/tablet/.ssh/authorized_keys` (mode 600).
- Fixed USB network: `10-usb0.network` → `172.16.42.1/30`; serial getty enabled.
- SSH: password login off after keys work; pubkey on; port 22.
- Optional Tailscale: `tailscaled` enabled, first `tailscale up` over the USB cable with an auth key.
- Hostname `peng-pad`; correct PARTUUID in `/boot/loader/entries/*.conf`.
- Verify in QEMU first: multi-user, SSH over a fake link, no failed units.

## Install to internal storage (later, destructive)

Arch has no Orchard `index.toml` yet. The plan is to replace the installed root while keeping Orchard's kernel, DTB, m1n1, and firmware:

1. Boot the verified image over USB/NBD once; confirm SSH.
2. Boot a RAM payload for a safe look at NAND.
3. Replace the root filesystem (`/dev/asp0n1p2`) with `root-v3.ext4` and fix the root PARTUUID in boot entries.
4. Reboot the installed system and verify SSH, root device, and `systemctl --failed`.

Safety: charged battery on wall power, rollback IPSW ready, `ALLOW_INTERNAL=1` and typed `ERASE`, one attempt per log, cold DFU after a failure.

## Agent access paths

- **USB cable:** host `172.16.42.2/30` ↔ iPad `172.16.42.1/30`, `cdc_ncm`, SSH as `tablet`. Pipeline stage 30 sets this up; debug tools can inspect it.
- **Wi-Fi/Tailscale:** optional second path after the system is installed and keys are working.

Keep the password, PIN, and private keys out of git and logs.
