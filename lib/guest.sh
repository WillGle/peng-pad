#!/usr/bin/env bash
# Shared SSH helpers for the host-backed or installed iPad guest.
# Read-only: callers decide which commands run on the guest.

GUEST=${GUEST:-tablet@172.16.42.1}
SSH_KEY=${SSH_KEY:-$HOME/.cache/orchard/private/ssh/id_ed25519}
GUEST_SSH_OPTS=(
  -F /dev/null
  -i "$SSH_KEY"
  -o UserKnownHostsFile=/dev/null
  -o StrictHostKeyChecking=no
  -o ConnectTimeout=6
)

guest_ssh() {
  ssh "${GUEST_SSH_OPTS[@]}" "$GUEST" "$@"
}

guest_alive() {
  timeout 8 ssh "${GUEST_SSH_OPTS[@]}" "$GUEST" true >/dev/null 2>&1
}

# guest_wait <seconds> <scope> : wait until SSH answers.
guest_wait() {
  local limit=$1 scope=$2 start now elapsed next_note=15
  start=$(date +%s)
  notify_info "$scope" "waiting for guest SSH at $GUEST (up to ${limit}s)"
  while :; do
    if guest_alive; then
      now=$(date +%s)
      notify_ok "$scope" "guest SSH is up after $((now - start))s"
      return 0
    fi
    now=$(date +%s)
    elapsed=$((now - start))
    if [ "$elapsed" -ge "$limit" ]; then
      notify_fail "$scope" "guest SSH did not answer within ${limit}s"
      return 1
    fi
    if [ "$elapsed" -ge "$next_note" ]; then
      notify_info "$scope" "still waiting for SSH (${elapsed}s/${limit}s)"
      next_note=$((next_note + 15))
    fi
    sleep 5
  done
}

guest_root_source() {
  local src
  src=$(guest_ssh 'findmnt -rn -o SOURCE /' 2>/dev/null || true)
  if [ -z "$src" ]; then
    src=$(guest_ssh 'while read -r dev mnt rest; do [ "$mnt" = / ] && { printf "%s\n" "$dev"; break; }; done < /proc/mounts' 2>/dev/null || true)
  fi
  printf '%s\n' "$src"
}
