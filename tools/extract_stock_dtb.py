#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Extract the DTB from an Android boot image (header v2).

    tools/extract_stock_dtb.py STOCK_BOOT.img OUT.dtb

The TB310XU's stock boot.img carries the DTB that MediaTek LK expects.  We
pass that DTB through untouched in our boot.img while the kernel itself uses
our mainline DTB.
"""
import struct
import sys

HEADER_V2_SIZE = 1660
BOOT_MAGIC = b"ANDROID!"


def align(value, page):
    return (value + page - 1) // page * page


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    data = open(sys.argv[1], "rb").read()
    if data[:8] != BOOT_MAGIC:
        sys.exit("not an Android boot image")
    (kernel_size, _kernel_addr, ramdisk_size, _ramdisk_addr, second_size,
     _second_addr, _tags_addr, page_size, header_version, _os_version) = \
        struct.unpack_from("<10I", data, 8)
    if header_version != 2:
        sys.exit(f"unsupported boot image header version {header_version} (need v2)")
    if page_size == 0 or page_size > 65536 or page_size & (page_size - 1):
        sys.exit(f"invalid page size {page_size}")
    recovery_size = struct.unpack_from("<I", data, 1632)[0]
    dtb_size = struct.unpack_from("<I", data, 1648)[0]
    if not dtb_size:
        sys.exit("boot image has no DTB")
    off = page_size
    off += align(kernel_size, page_size)
    off += align(ramdisk_size, page_size)
    off += align(second_size, page_size)
    off += align(recovery_size, page_size)
    dtb = data[off:off + dtb_size]
    # Stock LK boot images carry a 64-byte Android dt_table wrapping the FDT
    # (magic 0xd7b7ab1e); plain v2 images may carry the FDT directly.
    if len(dtb) != dtb_size or dtb[:4] not in (b"\xd0\x0d\xfe\xed", b"\xd7\xb7\xab\x1e"):
        sys.exit("DTB not found at expected offset (bad boot image?)")
    with open(sys.argv[2], "wb") as f:
        f.write(dtb)
    print(f"wrote {sys.argv[2]} ({dtb_size} bytes from {sys.argv[1]} + {off:#x})")


if __name__ == "__main__":
    main()
