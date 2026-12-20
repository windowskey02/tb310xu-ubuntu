#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Fetch the unmodified Ubuntu 24.04 busybox-static arm64 binary used by
# make-boot.sh (GPL-2.0; source package `busybox` in the Ubuntu archive).
# The extracted binary is git-ignored and not redistributed by this repo.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
URL=${BUSYBOX_URL:-https://ports.ubuntu.com/ubuntu-ports/pool/main/b/busybox/busybox-static_1.36.1-6ubuntu3.1_arm64.deb}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "=== Fetching Ubuntu busybox-static (arm64) ==="
curl -4fsSL "$URL" -o "$TMP/busybox-static.deb"
SUM=$(sha256sum "$TMP/busybox-static.deb" | cut -d" " -f1)
echo "busybox-static deb sha256: $SUM"
dpkg-deb -x "$TMP/busybox-static.deb" "$TMP/root"
install -m 755 "$TMP/root/usr/bin/busybox" "$HERE/bin/busybox"
echo "installed $HERE/bin/busybox"
