#!/usr/bin/env bash
# Resume the password/polkit recovery on an already-running Orchard RAM payload.
# No DFU needed. The RAM payload must be reachable as root at 172.16.42.1.
set -uo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
LOG="$ROOT/logs/resume-recovery-ram.log"
STAMP=$(date +%Y%m%d-%H%M%S)
PASS=$(cat "$ROOT/secrets/password.txt")
RAM_HOST=172.16.42.1
PWFILE=/tmp/opencode/tablet-pwline
INSTALL_KEY="$HOME/.cache/orchard/private/ssh/id_ed25519"
SSH=(ssh -F /dev/null -i "$INSTALL_KEY" -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no -o ConnectTimeout=6 "tablet@$RAM_HOST")
mkdir -p "$ROOT/logs" "$ROOT/backups"
printf 'tablet:%s\n' "$PASS" >"$PWFILE"
chmod 600 "$PWFILE"

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
: >"$LOG"

if ! orchard exec --host "$RAM_HOST" --ram -- true >>"$LOG" 2>&1; then
  log "RAM payload not reachable; abort"
  exit 1
fi
log "RAM payload reachable; pushing password line"
orchard push --host "$RAM_HOST" --ram "$PWFILE" /tmp/tablet-pwline >>"$LOG" 2>&1 || {
  log "push failed"; exit 1; }

log "mounting rootfs, resetting password, installing polkit rule"
orchard exec --host "$RAM_HOST" --ram -- sh -c '
  set -e
  cleanup() {
    umount /mnt/root/sys /mnt/root/proc /mnt/root/dev 2>/dev/null || true
    umount /mnt/root 2>/dev/null || true
  }
  trap cleanup EXIT
  blockdev --setrw /dev/asp0n1 2>/dev/null || true
  blockdev --setrw /dev/asp0n1p2 2>/dev/null || true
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
log "password/polkit step exited $rc"
orchard exec --host "$RAM_HOST" --ram -- rm -f /tmp/tablet-pwline >>"$LOG" 2>&1 || true
if [[ $rc -ne 0 ]]; then
  log "password step failed; not warm-restarting"
  exit "$rc"
fi

log "warm-restarting installed Omarchy"
orchard exec --host "$RAM_HOST" --ram -- sh -c '
  set -e
  mkdir -p /mnt/boot
  mount -t vfat /dev/asp0n1p1 /mnt/boot
  echo "== boot files =="
  ls -la /mnt/boot
  echo "== boot entries =="
  cat /mnt/boot/loader/entries/*.conf 2>/dev/null || true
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

log "waiting for installed Omarchy to return"
ready=0
for _ in $(seq 1 180); do
  if "${SSH[@]}" 'uname -a' >>"$LOG" 2>&1; then ready=1; break; fi
  sleep 1
done
if [[ $ready -ne 1 ]]; then
  log "installed system SSH did not return"
  exit 1
fi
log "installed system is back; checking sudo"
if ! printf '%s\n' "$PASS" | "${SSH[@]}" 'sudo -S -k id' >>"$LOG" 2>&1; then
  log "sudo still incorrect"
  exit 1
fi
log "sudo password is correct"
printf '%s\n' "$PASS" | "${SSH[@]}" "sudo -S sh -c 'ip route add default via 172.16.42.2 dev usb0 2>/dev/null || true; echo nameserver 1.1.1.1 > /etc/resolv.conf; echo nameserver 8.8.8.8 >> /etc/resolv.conf'" >>"$LOG" 2>&1 || true

log "backing up tablet config"
"${SSH[@]}" 'tar -C /home/tablet -czf - --exclude=.cache --exclude=.local/share/Trash .config .mozilla reader-home 2>/dev/null' \
  >"$ROOT/backups/tablet-config-$STAMP.tar.gz" 2>>"$LOG" || log "backup failed (continuing)"
log "backup: $ROOT/backups/tablet-config-$STAMP.tar.gz"

log "running post-recovery setup"
{ printf '%s\n' "$PASS"; cat "$ROOT/scripts/recovery/post-recovery.sh"; } | \
  "${SSH[@]}" 'sudo -S bash -s' >>"$LOG" 2>&1
rc=$?
log "post-recovery exited $rc"
exit "$rc"
