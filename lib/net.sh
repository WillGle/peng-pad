#!/usr/bin/env bash
# Shared host-side USB-network helpers (CDC NCM between host and iPad).
# Detection functions are read-only. net_ensure_ncm_ip is the only writer and
# is used by the boot/install pipeline, never by the debug scripts.

# NET_SYSFS is a test seam: point it at a fake sysfs tree to prove that a
# PCI-backed interface such as enp2s0 is never mistaken for the USB gadget.
NET_SYSFS=${NET_SYSFS:-/sys/class/net}

net_iface_driver() {
  local ifc=${1:-} base=${NET_SYSFS:-/sys/class/net}
  [ -n "$ifc" ] || return 1
  basename "$(readlink -f "$base/$ifc/device/driver" 2>/dev/null || true)" 2>/dev/null || true
}

net_ncm_iface() {
  local base=${NET_SYSFS:-/sys/class/net}
  local i name driver devpath
  for i in "$base"/*; do
    [ -e "$i" ] || continue
    name=${i##*/}
    driver=$(net_iface_driver "$name")
    case "$driver" in
      cdc_ncm|cdc_ether) printf '%s\n' "$name"; return 0 ;;
    esac
  done
  # Fallback for kernels that do not expose the driver link as expected.
  # Only accept USB-backed devices: enp2s0 is PCI and must never be selected.
  for i in "$base"/*; do
    [ -e "$i" ] || continue
    name=${i##*/}
    devpath=$(readlink -f "$i/device" 2>/dev/null || true)
    [ -n "$devpath" ] || continue
    case "$devpath" in
      */usb[0-9]*/*) printf '%s\n' "$name"; return 0 ;;
    esac
  done
  return 1
}

# ncm_wait <seconds> <scope> : wait for a USB-backed NCM interface and print it.
# The 1014 gadget can enumerate before cdc_ncm binds, so stages must wait here
# instead of concluding that SSH is broken.
ncm_wait() {
  local limit=${1:-90} scope=${2:-net} start elapsed ifc next_note=10
  start=$(date +%s)
  while :; do
    if ifc=$(net_ncm_iface) && [ -n "$ifc" ]; then
      printf '%s\n' "$ifc"
      return 0
    fi
    elapsed=$(($(date +%s) - start))
    if [ "$elapsed" -ge "$limit" ]; then
      notify_fail "$scope" "no USB NCM interface after ${limit}s"
      notify_info "$scope" "inspect: ./debug/gadget.sh ; ./debug/net.sh"
      return 1
    fi
    if [ "$elapsed" -ge "$next_note" ]; then
      notify_info "$scope" "still waiting for a USB NCM interface (${elapsed}s/${limit}s)"
      next_note=$((next_note + 15))
    fi
    sleep 1
  done
}

net_ncm_has_ip() {
  local ifc=${1:-}
  [ -n "$ifc" ] || ifc=$(net_ncm_iface) || return 1
  ip -4 -o addr show dev "$ifc" 2>/dev/null | grep -q '172\.16\.42\.2/30'
}

net_ncm_links() {
  local ifc=${1:-}
  [ -n "$ifc" ] || ifc=$(net_ncm_iface) || return 1
  ip -br addr show dev "$ifc" 2>/dev/null
}

# net_ensure_ncm_ip : add 172.16.42.2/30.
# The pipeline sources lib/net.sh after lib.sh, which sets the SUDO array.
# Debug scripts do not define SUDO and stay read-only; they never call this.
net_ensure_ncm_ip() {
  local ifc
  local -a rootcmd=()
  ifc=$(net_ncm_iface) || return 1
  if net_ncm_has_ip "$ifc"; then
    return 0
  fi
  if declare -p SUDO >/dev/null 2>&1 && [ "${#SUDO[@]}" -gt 0 ]; then
    rootcmd=("${SUDO[@]}")
  elif [ "$(id -u)" -ne 0 ]; then
    rootcmd=(sudo -n)
  fi
  "${rootcmd[@]}" ip addr add 172.16.42.2/30 dev "$ifc" 2>/dev/null || return 1
  "${rootcmd[@]}" ip link set "$ifc" up 2>/dev/null || true
  net_ncm_has_ip "$ifc"
}

net_guest_ping() {
  ping -c 1 -W 1 172.16.42.1 >/dev/null 2>&1
}
