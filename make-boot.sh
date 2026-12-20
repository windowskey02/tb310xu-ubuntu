#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build a bootable Android boot.img v2 for Lenovo Tab M9 (TB310XU).
# Uses tools/wrapper.S (GPL-2.0-or-later, from the SM-A137F Ubuntu port) so
# MediaTek LK gets the exact stock DTB while Linux 7.3 gets our clean
# mt6768-lenovo-tb310xu.dtb.  The stock DTB is read from vendor/stock_boot_dtb.dtb
# (git-ignored; extract it from the user's stock boot.img with extract-firmware.sh).
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BASE=${TB310XU_BASE:-$(cd "$HERE/.." && pwd)}
OUT_K=${KERNEL_OUT:-$BASE/out/linux-7.3}
INITRAMFS_DIR=${1:-$HERE/initramfs-ubuntu}
OUT_IMG=${2:-$BASE/out/boot_tb310xu_noble.img}

IMAGE="$OUT_K/arch/arm64/boot/Image"
DTB="$OUT_K/arch/arm64/boot/dts/mediatek/mt6768-lenovo-tb310xu.dtb"
STOCK_DTB=${STOCK_DTB:-$HERE/vendor/stock_boot_dtb.dtb}
BUSYBOX=${BUSYBOX:-$HERE/bin/busybox}
WRAPPER_S="$HERE/tools/wrapper.S"
MKBOOTIMG="$HERE/tools/mkbootimg.py"
CC=${CROSS_COMPILE:-aarch64-linux-gnu-}

# Match TB310XU stock boot.img header v2 layout identically
WRAPPER_BASE=0x40080000
RAMDISK=0x47c80000
KERNEL_LOAD=0x50000000
DTB_LOAD=0x4fe00000
LKDTB_LOAD=0x4fd00000
LKDTB_SIZE=0x100000

RAMOOPS="ramoops.mem_address=0x4d010000 ramoops.mem_size=0xe0000 ramoops.console_size=0x40000 ramoops.pmsg_size=0x10000 ramoops.ecc=16"
BOOTARGS="console=tty0 loglevel=8 rdinit=/init clk_ignore_unused pd_ignore_unused fbcon=font:TER16x32 bdev_allow_write_mounted=1 $RAMOOPS"

for f in "$IMAGE" "$DTB" "$STOCK_DTB" "$BUSYBOX" "$WRAPPER_S" "$MKBOOTIMG"; do
	if [ ! -f "$f" ]; then
		echo "MISSING: $f" >&2
		case "$f" in
			"$STOCK_DTB") echo "  Run ./extract-firmware.sh with your stock TB310XU package." >&2 ;;
			"$BUSYBOX") echo "  Run ./fetch-busybox.sh (fetches Ubuntu busybox-static)." >&2 ;;
			"$IMAGE"|"$DTB") echo "  Build the kernel from the TB310XU Linux 7.3 tree with KERNEL_OUT=$OUT_K." >&2 ;;
		esac
		exit 1
	fi
done

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$(dirname "$OUT_IMG")"

# Pack initramfs
mkdir -p "$W/rd/bin" "$W/rd/dev" "$W/rd/proc" "$W/rd/sys" "$W/rd/tmp" "$W/rd/mnt" "$W/rd/var/run"
cp -a "$INITRAMFS_DIR/." "$W/rd/"
cp "$BUSYBOX" "$W/rd/bin/busybox"
chmod 755 "$W/rd/init" "$W/rd/bin/busybox"
(cd "$W/rd" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet | gzip -9n) > "$W/ramdisk.cpio.gz"
RDSIZE=$(stat -c %s "$W/ramdisk.cpio.gz")

# Inject cmdline + ramdisk range into our mainline DTB
cp "$DTB" "$W/tb310xu.dtb"
fdtput -t s "$W/tb310xu.dtb" /chosen bootargs "$BOOTARGS"
fdtput -t x "$W/tb310xu.dtb" /chosen linux,initrd-start 0x0 $(printf '%#x' $RAMDISK)
fdtput -t x "$W/tb310xu.dtb" /chosen linux,initrd-end 0x0 $(printf '%#x' $((RAMDISK + RDSIZE)))

# Compile wrapper.S embedding Image + tb310xu.dtb
cp "$IMAGE" "$W/Image"
"${CC}gcc" -c -o "$W/wrapper.o" -I"$W" \
	-DKERNEL_LOAD=$KERNEL_LOAD -DDTB_LOAD=$DTB_LOAD \
	-DLKDTB_LOAD=$LKDTB_LOAD -DLKDTB_SIZE=$LKDTB_SIZE \
	-DKERNEL='"Image"' -DDTB='"tb310xu.dtb"' \
	"$WRAPPER_S"
"${CC}ld" -Ttext=$WRAPPER_BASE -o "$W/wrapper.elf" "$W/wrapper.o"
"${CC}objcopy" -O binary "$W/wrapper.elf" "$W/wrapper.bin"
gzip -9n < "$W/wrapper.bin" > "$W/wrapper.gz"
KSIZE=$(stat -c %s "$W/wrapper.bin")
[ $((KERNEL_LOAD)) -gt $((WRAPPER_BASE + KSIZE)) ] || { echo "ERROR: wrapper overlaps KERNEL_LOAD!" >&2; exit 1; }

# Pack Android boot.img v2 with EXACT stock TB310XU DTB for LK
python3 "$MKBOOTIMG" \
	--header_version 2 --pagesize 2048 \
	--base 0x40000000 --kernel_offset 0x00080000 --ramdisk_offset 0x07c80000 \
	--tags_offset 0x0bc80000 --dtb_offset 0x0bc80000 \
	--kernel "$W/wrapper.gz" --ramdisk "$W/ramdisk.cpio.gz" --dtb "$STOCK_DTB" \
	--cmdline "bootopt=64S3,32N2,64N2" \
	-o "$OUT_IMG"

echo "OK: $OUT_IMG"
echo "  boot.img size : $(stat -c %s "$OUT_IMG") bytes"
echo "  wrapper size  : $KSIZE bytes (gz: $(stat -c %s "$W/wrapper.gz"))"
echo "  ramdisk size  : $RDSIZE bytes"
echo "  stock dtb size: $(stat -c %s "$STOCK_DTB") bytes"
