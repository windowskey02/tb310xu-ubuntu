#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Build the aarch64 userspace helpers from the GPL sources in tools/.
#   rootfs-overlay/usr/local/sbin/tb310xu-mdinit  (a13-mdinit.c)
#   bin/lpmap                                     (a13-lpmap.c)
# Both outputs are git-ignored; the sources are in this repo.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
CC=${CROSS_COMPILE:-aarch64-linux-gnu-}gcc
OUT_MDINIT="$HERE/../rootfs-overlay/usr/local/sbin/tb310xu-mdinit"
OUT_LPMAP="$HERE/../bin/lpmap"

"$CC" -O2 -o "$OUT_MDINIT" "$HERE/a13-mdinit.c"
chmod 755 "$OUT_MDINIT"
"$CC" -static -O2 -o "$OUT_LPMAP" "$HERE/a13-lpmap.c"
chmod 755 "$OUT_LPMAP"
echo "built $OUT_MDINIT and $OUT_LPMAP"
