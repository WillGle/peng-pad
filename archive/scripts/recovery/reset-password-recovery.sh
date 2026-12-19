#!/usr/bin/env bash
# One-DFU recovery: boot Orchard's RAM Linux over ibss, reset the installed
# tablet password offline, add the NetworkManager polkit rule, warm-restart
# into Omarchy, then install the remote-work client tools (openssh/tmux/mosh).
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
# shellcheck source=legacy-auto-guard.sh
. "$ROOT/scripts/legacy/legacy-auto-guard.sh"
legacy_auto_guard "$(basename "$0")" || exit $?
source "$ROOT/scripts/legacy/lib.sh"
LOG="$ROOT/logs/reset-password-recovery.log"
STAMP=$(date +%Y%m%d-%H%M%S)
LIB=/nix/store/qfqamgswkdrm9klxw335dwcazlc5r2v9-libusb-1.0.29/lib
export LD_LIBRARY_PATH="$LIB"
PASS=$(cat "$ROOT/secrets/password.txt")
INSTALL_KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
RAM_HOST=172.16.42.1
PWFILE=/tmp/opencode/tablet-pwline
printf 'tablet:%s\n' "$PASS" >"$PWFILE"
chmod 600 "$PWFILE"
SSH="ssh -F /dev/null -i $INSTALL_KEY -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no -o ConnectTimeout=6 tablet@$RAM_HOST"
mkdir -p "$ROOT/logs" "$ROOT/state"
exec 9>"$ROOT/state/reset-password-recovery.lock"
if ! flock -n 9; then echo "reset-password-recovery already running" >&2; exit 0; fi
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
usb_product() { cat /sys/bus/usb/devices/1-1/idProduct 2>/dev/null || true; }

: >"$LOG"
log "waiting for DFU (05ac:1227); do the Power+Home cold reset now"
deadline=$((SECONDS + 1800))
while (( SECONDS < deadline )); do
  [[ "$(usb_product)" == "1227" ]] && break
  sleep 1
done
if [[ "$(usb_product)" != "1227" ]]; then
  log "timeout: no DFU in 30 minutes"
  exit 1
fi

log "DFU detected; disabling MFi fast-charge for the DFU interface"
timeout 10 pkexec sh -c '
  rmmod apple_mfi_fastcharge 2>/dev/null || true
  udevadm control --reload 2>/dev/null || true
  udevadm trigger --subsystem-match=usb 2>/dev/null || true
' >>"$LOG" 2>&1 || true

log "booting hardware-check RAM payload via ibss"
orchard run hardware-check --device j71 --ibss --busy-cpu --wait 300 >>"$LOG" 2>&1
rc=$?
if [[ $rc -ne 0 ]]; then
  log "orchard run failed with $rc; inspect the log"
  exit 1
fi

log "waiting for the RAM payload SSH"
ready=0
for _ in $(seq 1 90); do
  if orchard exec --host "$RAM_HOST" --ram -- uname -a >>"$LOG" 2>&1; then ready=1; break; fi
  sleep 1
done
if [[ $ready -ne 1 ]]; then
  log "RAM payload SSH did not come up"
  exit 1
fi
log "RAM payload is up; pushing the password line"
orchard push --host "$RAM_HOST" --ram "$PWFILE" /tmp/tablet-pwline >>"$LOG" 2>&1 || {
  log "push failed"; exit 1; }

log "mounting installed rootfs and resetting the tablet password"
orchard exec --host "$RAM_HOST" --ram -- sh -c '
  set -e
  cleanup() {
    umount /mnt/root/sys /mnt/root/proc /mnt/root/dev 2>/dev/null || true
    umount /mnt/root 2>/dev/null || true
  }
  trap cleanup EXIT
  modprobe ext4 2>/dev/null || true
  mkdir -p /mnt/root
  mount -t ext4 /dev/asp0n1p2 /mnt/root
  mount --bind /dev /mnt/root/dev
  mount --bind /proc /mnt/root/proc
  mount --bind /sys /mnt/root/sys
  chroot /mnt/root /usr/bin/chpasswd < /tmp/tablet-pwline
  chroot /mnt/root /usr/bin/passwd -S tablet
  mkdir -p /mnt/root/etc/polkit-1/rules.d
  chmod 755 /mnt/root/etc/polkit-1/rules.d
  cat > /mnt/root/etc/polkit-1/rules.d/61-tablet-network.rules <<RULE
polkit.addRule(function(action, subject) {
  if (subject.user == "tablet" &&
      (action.id == "org.freedesktop.NetworkManager.network-control" ||
       action.id == "org.freedesktop.NetworkManager.settings.modify.system" ||
       action.id == "org.freedesktop.NetworkManager.wifi.scan" ||
       action.id == "org.freedesktop.NetworkManager.enable-disable-wifi" ||
       action.id == "org.freedesktop.NetworkManager.enable-disable-network")) {
    return polkit.Result.YES;
  }
});
RULE
  chmod 644 /mnt/root/etc/polkit-1/rules.d/61-tablet-network.rules
  echo "== polkit rule installed =="
  cat /mnt/root/etc/polkit-1/rules.d/61-tablet-network.rules
' >>"$LOG" 2>&1
rc=$?
log "password step exited $rc"
orchard exec --host "$RAM_HOST" --ram -- rm -f /tmp/tablet-pwline >>"$LOG" 2>&1 || true

log "warm-restarting the installed Omarchy via kexec"
orchard exec --host "$RAM_HOST" --ram -- sh -c '
  set -e
  mkdir -p /mnt/boot
  mount -t vfat /dev/asp0n1p1 /mnt/boot
  echo "== boot files =="
  ls -la /mnt/boot
  K=$(ls /mnt/boot/Image 2>/dev/null | head -1)
  [ -n "$K" ] || K=$(ls /mnt/boot/Image.gz 2>/dev/null | head -1)
  I=$(ls /mnt/boot/initramfs* 2>/dev/null | head -1)
  C=$(cat /mnt/boot/loader/entries/*.conf 2>/dev/null | sed -n "s/^options //p" | head -1)
  [ -n "$C" ] || C="fbcon=map:9 vt.global_cursor_default=0"
  echo "K=$K I=$I C=$C"
  [ -n "$K" ] && [ -n "$I" ] || { echo "missing kernel or initramfs"; exit 1; }
  case "$K" in *.gz) gzip -dc "$K" > /tmp/Image; K=/tmp/Image;; esac
  /usr/sbin/orchard-warm-restart "$K" "$I" "$C"
' >>"$LOG" 2>&1 || true

log "waiting for the installed Omarchy to come back"
ready=0
for _ in $(seq 1 150); do
  if $SSH 'uname -a' >>"$LOG" 2>&1; then ready=1; break; fi
  sleep 1
done
if [[ $ready -ne 1 ]]; then
  log "installed system SSH did not return; it may still boot, or a second DFU + orchard launch --ibss is needed"
  exit 1
fi
log "installed system is back; checking the reset sudo password"
if printf '%s\n' "$PASS" | $SSH 'sudo -S -k id' >>"$LOG" 2>&1; then
  log "sudo password is correct"
  printf '%s\n' "$PASS" | $SSH "sudo -S sh -c 'ip route add default via 172.16.42.2 dev usb0 2>/dev/null || true; echo nameserver 1.1.1.1 > /etc/resolv.conf; echo nameserver 8.8.8.8 >> /etc/resolv.conf'" >>"$LOG" 2>&1 || true

  log "backing up tablet config (no cache)"
  mkdir -p "$ROOT/backups"
  $SSH 'tar -C /home/tablet -czf - --exclude=.cache --exclude=.local/share/Trash .config .mozilla reader-home 2>/dev/null' \
    >"$ROOT/backups/tablet-config-$STAMP.tar.gz" 2>>"$LOG" || log "config backup failed (continuing)"
  log "backup: $ROOT/backups/tablet-config-$STAMP.tar.gz"

  log "running post-recovery setup (polkit check + openssh/tmux/mosh)"
  { printf '%s\n' "$PASS"; cat "$ROOT/scripts/recovery/post-recovery.sh"; } | \
    $SSH 'sudo -S bash -s' >>"$LOG" 2>&1
  rc=$?
  log "post-recovery exited $rc"
  exit "$rc"
fi
log "sudo password still incorrect; post-recovery skipped"
exit 1
