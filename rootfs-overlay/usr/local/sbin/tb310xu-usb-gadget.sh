#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
set -e
CFS=/sys/kernel/config
mountpoint -q "$CFS" || mount -t configfs configfs "$CFS" || true
G="$CFS/usb_gadget/g1"
if [ ! -d "$G" ]; then
	mkdir -p "$G/strings/0x409" "$G/functions/rndis.usb0" "$G/functions/acm.gs0" "$G/configs/c.1/strings/0x409"
	echo 0x1d6b > "$G/idVendor"
	echo 0x0104 > "$G/idProduct"
	echo "Lenovo" > "$G/strings/0x409/manufacturer"
	echo "TB310XU (Ubuntu 24.04)" > "$G/strings/0x409/product"
	echo "RNDIS + ACM" > "$G/configs/c.1/strings/0x409/configuration"
	echo 02:00:00:31:00:01 > "$G/functions/rndis.usb0/dev_addr"
	echo 02:00:00:31:00:10 > "$G/functions/rndis.usb0/host_addr"
	ln -sf "$G/functions/rndis.usb0" "$G/configs/c.1/"
	ln -sf "$G/functions/acm.gs0" "$G/configs/c.1/"
fi
UDC=$(ls /sys/class/udc 2>/dev/null | head -n1)
if [ -n "$UDC" ]; then
	CUR=$(cat "$G/UDC" 2>/dev/null || true)
	[ "$CUR" = "$UDC" ] || echo "$UDC" > "$G/UDC"
	IF=$(cat "$G/functions/rndis.usb0/ifname")
	ip link set lo up || true
	ip link set "$IF" up || true
	ip addr replace 172.16.42.1/24 dev "$IF"
	mkdir -p /run/tb310xu
	printf 'start 172.16.42.100\nend 172.16.42.120\ninterface %s\nmax_leases 4\nlease_file /run/tb310xu/udhcpd.leases\n' "$IF" > /run/tb310xu/udhcpd.conf
	touch /run/tb310xu/udhcpd.leases
	exec /usr/sbin/udhcpd -f /run/tb310xu/udhcpd.conf
fi
