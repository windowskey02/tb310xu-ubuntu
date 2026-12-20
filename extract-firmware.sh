#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Extract the TB310XU proprietary firmware files from the user's own stock
# firmware package into ./vendor/firmware (and the stock boot DTB into
# ./vendor/stock_boot_dtb.dtb).  These files are NOT redistributed by this
# repo; vendor/ is git-ignored.
#
# Usage (arguments may be mixed, one or more):
#   ./extract-firmware.sh /path/to/TB310XU_*_ROW      stock package dir
#   ./extract-firmware.sh /path/to/super.img           sparse or raw super
#   ./extract-firmware.sh /path/to/boot.img            stock boot DTB only
#   ./extract-firmware.sh /path/to/tb310xu_opensource_*.tar.gz
#                                                      FocalTech touch firmware
#   ./extract-firmware.sh /path/to/FT8201AB_*_TM_*.i   FocalTech touch firmware
#   ./extract-firmware.sh /path/to/vendor-root         already-extracted vendor
#
# A stock package directory contains image/super.img and image/boot.img (the
# Lenovo TB310XU_*_ROW package layout).  super.img may be Android sparse;
# simg2img (Ubuntu package android-sdk-libsparse-utils) is used if needed.
# vendor_a is extracted with tools/lpunpack.py and /firmware with debugfs
# (e2fsprogs).  The touch firmware is taken from Lenovo's GPL kernel source
# release (the FT8201AB_*_TM_*.i C array), converted to raw firmware.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/vendor/firmware"
VENDOR="$HERE/vendor"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/tb310xu-fw.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

if [ $# -lt 1 ]; then
	sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//' >&2
	exit 2
fi

mkdir -p "$OUT/focaltech" "$OUT/mediatek/mt6768"
MISSING=0

# Locate a file by basename in the extracted vendor tree or a directory.
find_in_dir() {
	[ -d "$2" ] || return 1
	found=$(find "$2" -type f -name "$1" 2>/dev/null | head -n1 || true)
	[ -n "$found" ] && { echo "$found"; return 0; }
	return 1
}

# Dump a file from an ext4 vendor_a image without needing root.
dump_from_vendor_img() {
	[ -n "${VENDOR_IMG:-}" ] || return 1
	rm -f "$TMP/fw_dump"
	debugfs -R "dump /firmware/$1 $TMP/fw_dump" "$VENDOR_IMG" >/dev/null 2>&1 || true
	[ -s "$TMP/fw_dump" ] && { echo "$TMP/fw_dump"; return 0; }
	rm -f "$TMP/fw_dump"
	return 1
}

# get SRC_NAME DEST_NAME [SUBDIR] [SOURCE_DIR]
get() {
	src=$1; dst=$2; sub=${3:-}; dir=${4:-}
	f=$(dump_from_vendor_img "$src" || true)
	[ -n "$f" ] || f=$(find_in_dir "$src" "${dir:-${SRC_DIR:-}}" || true)
	if [ -z "$f" ]; then
		echo "MISSING: $src" >&2
		MISSING=$((MISSING + 1))
		return 0
	fi
	mkdir -p "$(dirname "$OUT/$sub/$dst")"
	cp "$f" "$OUT/$sub/$dst"
	chmod 644 "$OUT/$sub/$dst"
	echo "  $src -> ${sub:+$sub/}$dst"
}

extract_touch_i() {
	# $1 = path to FT8201AB_..._TM_..._app.i
	python3 "$HERE/tools/convert_ft8201ab_fw.py" "$1" "$OUT/focaltech/ft8201ab_tm.bin"
	chmod 644 "$OUT/focaltech/ft8201ab_tm.bin"
	echo "  $(basename "$1") -> focaltech/ft8201ab_tm.bin"
}

SRC_DIR=""
VENDOR_IMG=""

for SRC in "$@"; do
	[ -e "$SRC" ] || { echo "not found: $SRC" >&2; exit 1; }

	# C array of FocalTech firmware from Lenovo's kernel source release.
	if [ -f "$SRC" ] && [ "${SRC%.i}" != "$SRC" ]; then
		extract_touch_i "$SRC"
		continue
	fi

	# Lenovo kernel source tarball: find the TM firmware C array inside.
	if [ -f "$SRC" ] && tar -tzf "$SRC" 2>/dev/null | grep -q 'FT8201AB_.*TM.*\.i$'; then
		MEM=$(tar -tzf "$SRC" | grep 'FT8201AB_.*TM.*\.i$' | head -n1)
		mkdir -p "$TMP/ksrc"
		tar -xzf "$SRC" -C "$TMP/ksrc" "$MEM"
		extract_touch_i "$TMP/ksrc/$MEM"
		continue
	fi

	# Stock boot.img: extract the DTB that MediaTek LK expects.
	if [ -f "$SRC" ] && [ "$(head -c 8 "$SRC" 2>/dev/null || true)" = "ANDROID!" ]; then
		python3 "$HERE/tools/extract_stock_dtb.py" "$SRC" "$VENDOR/stock_boot_dtb.dtb"
		echo "  stock boot DTB -> $VENDOR/stock_boot_dtb.dtb"
		continue
	fi

	# Stock package directory, super.img, or extracted vendor root.
	SUPER=""
	SRC_DIR=$SRC
	if [ -d "$SRC" ] && [ -f "$SRC/image/super.img" ]; then
		SUPER="$SRC/image/super.img"
		BOOT="$SRC/image/boot.img"
	elif [ -f "$SRC" ] && [ "$(basename "$SRC")" = "super.img" ]; then
		SUPER=$SRC
		BOOT="$(dirname "$SRC")/boot.img"
	elif [ -d "$SRC" ] && [ -d "$SRC/firmware" ]; then
		: # extracted vendor root: firmware files found by find_in_dir
	elif [ -d "$SRC" ] && [ -d "$SRC/image" ] && [ -f "$SRC/image/boot.img" ]; then
		BOOT="$SRC/image/boot.img"
	elif [ -f "$SRC" ] && debugfs -R "stat /firmware" "$SRC" 2>/dev/null | grep -q 'Type: directory'; then
		VENDOR_IMG=$SRC
		SRC_DIR=""
	else
		echo "unrecognised input: $SRC" >&2
		exit 1
	fi

	if [ -n "$SUPER" ]; then
		RAW="$SUPER"
		if [ "$(dd if="$SUPER" bs=4 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "3aff26ed" ]; then
			command -v simg2img >/dev/null 2>&1 || {
				echo "super.img is sparse; install android-sdk-libsparse-utils (simg2img)" >&2
				exit 1
			}
			echo "=== Unsparsing $(basename "$SUPER") ==="
			simg2img "$SUPER" "$TMP/super.raw"
			RAW="$TMP/super.raw"
		fi
		echo "=== Extracting vendor_a from $(basename "$SUPER") ==="
		python3 "$HERE/tools/lpunpack.py" "$RAW" "$TMP" vendor_a >/dev/null
		VENDOR_IMG="$TMP/vendor_a.img"
		SRC_DIR=""
	fi

	if [ -n "${BOOT:-}" ] && [ -f "$BOOT" ]; then
		python3 "$HERE/tools/extract_stock_dtb.py" "$BOOT" "$VENDOR/stock_boot_dtb.dtb"
		echo "  stock boot DTB -> $VENDOR/stock_boot_dtb.dtb"
	fi

	echo "=== Copying firmware to $OUT ==="
	for f in WIFI_RAM_CODE_soc1_0_1a_1.bin \
		soc1_0_patch_mcu_1a_1_hdr.bin soc1_0_ram_bt_1a_1_hdr.bin \
		soc1_0_ram_mcu_1a_1_hdr.bin soc1_0_ram_wifi_1a_1_hdr.bin \
		WMT_SOC.cfg BT_FW.cfg; do
		get "$f" "$f"
	done
	# The vendor partition calls these files differently from the names the
	# mainline drivers request.
	get aw883xx_acf.bin aw88395_acf.bin
	get FT8201AB_8P95_app_tm.bin ft8201ab_tm.bin focaltech
	VENDOR_IMG=""
	SRC_DIR=""
done

if [ ! -f "$OUT/focaltech/ft8201ab_tm.bin" ]; then
	echo "NOTE: focaltech/ft8201ab_tm.bin still missing; pass Lenovo's kernel source tarball" >&2
	echo "      (tb310xu_opensource_*.tar.gz) or FT8201AB_*_TM_*.i to this script." >&2
fi
if [ ! -f "$VENDOR/stock_boot_dtb.dtb" ]; then
	echo "NOTE: vendor/stock_boot_dtb.dtb still missing; pass the stock boot.img or package." >&2
fi

[ "$MISSING" -eq 0 ] || { echo "$MISSING input(s) missing" >&2; exit 1; }
echo "Done. Firmware is in $OUT and $VENDOR/stock_boot_dtb.dtb (git-ignored, not redistributed)."
