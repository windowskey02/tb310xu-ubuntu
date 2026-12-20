#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu
NV=/lib/firmware/mediatek/mt6768/bt_nvram.bin

# Pull BT NVRAM from the device's nvdata partition if not already present.
if [ ! -r "$NV" ] && [ -e /dev/disk/by-partlabel/nvdata ]; then
  M=$(mktemp -d)
  if mount -o ro,nodev,nosuid,noexec,noload /dev/disk/by-partlabel/nvdata "$M" 2>/dev/null; then
    for cand in \
      "$M/APCFG/APRDEB/BT_Addr" \
      "$M/nvram/APCFG/APRDEB/BT_Addr" \
      "$M/bt_nvram.bin"; do
      if [ -r "$cand" ] && [ "$(wc -c < "$cand")" -ge 6 ]; then
        mkdir -p "$(dirname "$NV")"
        cp "$cand" "$NV"
        chmod 644 "$NV"
        break
      fi
    done
    umount "$M" 2>/dev/null || true
  fi
  rmdir "$M" 2>/dev/null || true
fi

ADDR=""
if [ -r "$NV" ]; then
  ADDR=$(od -An -tx1 -N6 "$NV" | awk '{print $1":"$2":"$3":"$4":"$5":"$6}')
  if ! echo "$ADDR" | grep -qxiE '([0-9a-f]{2}:){5}[0-9a-f]{2}' || \
     echo "$ADDR" | grep -qxiE '(00:){5}00|(ff:){5}ff'; then
    ADDR=""
  fi
fi

# Fallback: derive a deterministic locally-administered MAC from device serial.
if [ -z "$ADDR" ]; then
  SEED=""
  for src in /proc/device-tree/serial-number /sys/block/mmcblk0/device/serial /etc/machine-id; do
    if [ -r "$src" ]; then
      SEED=$(tr -d '\0\r\n' < "$src")
      [ -n "$SEED" ] && break
    fi
  done
  [ -n "$SEED" ] || SEED="tb310xu-default-bt"
  HASH=$(printf '%s' "$SEED" | sha256sum | cut -c1-10)
  ADDR=$(printf '02:%s:%s:%s:%s:%s' \
    "$(echo "$HASH" | cut -c1-2)" \
    "$(echo "$HASH" | cut -c3-4)" \
    "$(echo "$HASH" | cut -c5-6)" \
    "$(echo "$HASH" | cut -c7-8)" \
    "$(echo "$HASH" | cut -c9-10)")
fi

for i in $(seq 30); do
  if sleep 1 | timeout -k 1 4 btmgmt --index 0 public-addr "$ADDR" 2>&1 | grep -q "Set Public Address complete"; then
    exit 0
  fi
  sleep 0.5
done
exit 1
