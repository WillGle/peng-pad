#!/usr/bin/env bash
# Shared USB helpers for the pipeline stages and read-only debug scripts.
# Reads sysfs only; never writes to USB, udev or the device.
#
# Source this file after lib/notify.sh when notifications are wanted.

# usb_apple_devices : print "sysfs_dir product_id" for every 05ac device.
usb_apple_devices() {
  local d
  for d in /sys/bus/usb/devices/*; do
    [ -r "$d/idVendor" ] || continue
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "05ac" ] || continue
    printf '%s %s\n' "$d" "$(cat "$d/idProduct" 2>/dev/null || echo '?')"
  done
}

# usb_product_dirs <product_id> : print matching sysfs directories.
usb_product_dirs() {
  local want=$1 d pid
  while read -r d pid; do
    [ "$pid" = "$want" ] && printf '%s\n' "$d"
  done < <(usb_apple_devices)
}

# usb_has_product <product_id>
usb_has_product() {
  local want=$1 d pid
  while read -r d pid; do
    [ "$pid" = "$want" ] && return 0
  done < <(usb_apple_devices)
  return 1
}

# usb_pwnd_state : "pwned" when a 1227 device's serial says PWND:[gaster],
# "plain" when a 1227 device is present without it, "none" otherwise.
usb_pwnd_state() {
  local d pid serial
  while read -r d pid; do
    [ "$pid" = 1227 ] || continue
    serial=$(cat "$d/serial" 2>/dev/null || true)
    case "$serial" in
      *PWND:*) printf 'pwned\n'; return 0 ;;
      *) printf 'plain\n'; return 0 ;;
    esac
  done < <(usb_apple_devices)
  printf 'none\n'
}

# usb_mode_name <product_id> : human-readable mode.
usb_mode_name() {
  case "$1" in
    1227) printf 'DFU' ;;
    1281) printf 'Recovery' ;;
    12ab) printf 'Restore environment or booted iOS setup (ambiguous)' ;;
    1014) printf 'Orchard Linux / m1n1 gadget' ;;
    12a8) printf 'booted iOS (normal mode)' ;;
    1280) printf 'Apple restore mode' ;;
    *) printf 'other Apple device' ;;
  esac
}

# usb_driver_for <sysfs_dir> : driver bound to the device, or "none".
usb_driver_for() {
  local link
  link=$(readlink "$1/driver" 2>/dev/null || true)
  [ -n "$link" ] && basename "$link" || printf 'none'
}

# usb_node_for <sysfs_dir> : /dev/bus/usb/BBB/DDD path.
usb_node_for() {
  local d=$1 bus dev
  bus=$(printf '%03d' "$(cat "$d/busnum" 2>/dev/null || echo 0)" 2>/dev/null || echo 000)
  dev=$(printf '%03d' "$(cat "$d/devnum" 2>/dev/null || echo 0)" 2>/dev/null || echo 000)
  printf '/dev/bus/usb/%s/%s\n' "$bus" "$dev"
}

# usb_interfaces <sysfs_dir> : print "interface driver" lines.
usb_interfaces() {
  local d=$1 i
  for i in "$d"/*:*; do
    [ -d "$i" ] || continue
    printf '%s %s\n' "$(basename "$i")" "$(usb_driver_for "$i")"
  done
}

# usb_describe <sysfs_dir> <product_id> : multiline human description.
usb_describe() {
  local d=$1 pid=$2 node
  node=$(usb_node_for "$d")
  printf '  path:      %s\n' "$d"
  printf '  product:   05ac:%s (%s)\n' "$pid" "$(usb_mode_name "$pid")"
  printf '  driver:    %s\n' "$(usb_driver_for "$d")"
  printf '  node:      %s%s\n' "$node" "$([ -w "$node" ] && printf ' (writable)' || printf ' (NOT writable)')"
  if [ "$pid" = "1281" ] || [ "$pid" = "12ab" ] || [ "$pid" = "1014" ]; then
    printf '  config:    bConfigurationValue=%s bNumInterfaces=%s\n' \
      "$(cat "$d/bConfigurationValue" 2>/dev/null || echo empty)" \
      "$(cat "$d/bNumInterfaces" 2>/dev/null || echo empty)"
  fi
  if [ "$pid" = "1014" ]; then
    local line
    while read -r line; do
      [ -n "$line" ] && printf '  iface:     %s\n' "$line"
    done < <(usb_interfaces "$d")
  fi
}

# usb_wait_product <product_id> <seconds> <scope> [label]
# Polls sysfs once per second. Returns 0 as soon as the product appears.
usb_wait_product() {
  local pid=$1 limit=$2 scope=$3 label=${4:-05ac:$1}
  local start now elapsed next_note=10
  start=$(date +%s)
  if usb_has_product "$pid"; then
    notify_ok "$scope" "$label already present"
    return 0
  fi
  notify_info "$scope" "waiting for $label (up to ${limit}s)"
  while :; do
    now=$(date +%s)
    elapsed=$((now - start))
    if usb_has_product "$pid"; then
      notify_ok "$scope" "$label present after ${elapsed}s"
      return 0
    fi
    if [ "$elapsed" -ge "$limit" ]; then
      notify_fail "$scope" "timeout after ${limit}s waiting for $label"
      return 1
    fi
    if [ "$elapsed" -ge "$next_note" ]; then
      notify_info "$scope" "still waiting for $label (${elapsed}s/${limit}s)"
      next_note=$((next_note + 10))
    fi
    sleep 0.2
  done
}
