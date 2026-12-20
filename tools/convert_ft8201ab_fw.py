#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Convert Lenovo's FocalTech firmware C array to the raw firmware blob.

    tools/convert_ft8201ab_fw.py FT8201AB_..._TM_..._app.i OUT.bin

Lenovo's GPL kernel source package for the TB310XU carries the FT8201AB touch
firmware as a C initialiser (`FT8201AB_*_TM_*_app.i`).  The mainline driver
requests `focaltech/ft8201ab_tm.bin`, so extract the bytes from that file.
The resulting firmware is proprietary FocalTech data; keep it out of git.
"""
import re
import sys


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    text = open(sys.argv[1], "r", encoding="utf-8", errors="replace").read()
    data = bytes(int(x, 16) for x in re.findall(r"0x[0-9a-fA-F]+", text))
    if len(data) < 0x10c:
        sys.exit(f"unexpected firmware array length {len(data)}")
    code_len = (data[0x100] << 8) | data[0x101]
    code_len_n = (data[0x102] << 8) | data[0x103]
    const_len = (data[0x108] << 8) | data[0x109]
    const_len_n = (data[0x10A] << 8) | data[0x10B]
    if code_len + code_len_n != 0xFFFF or const_len + const_len_n != 0xFFFF:
        sys.exit("bad FT8201AB header checksums")
    with open(sys.argv[2], "wb") as f:
        f.write(data)
    print(f"wrote {sys.argv[2]} ({len(data)} bytes)")


if __name__ == "__main__":
    main()
