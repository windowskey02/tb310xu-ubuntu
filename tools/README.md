# Tools and helper sources

Everything in this directory is included so the binaries and boot tools used
by the TB310XU Ubuntu image have corresponding source or reproducible build
steps in the public repository.

- `a13-mdinit.c` (GPL-2.0-or-later, from the SM-A137F Ubuntu port's `tools/`
  at <https://github.com/chelovechishee/sm-a137f-ubuntu>, author
  chelovechishee): modem init/FS helper installed as
  `/usr/local/sbin/tb310xu-mdinit`.
- `a13-lpmap.c` (GPL-2.0-or-later, same origin): `lpmap` device-mapper
  helper built as `bin/lpmap`.
- `wrapper.S` (GPL-2.0-or-later, from the SM-A137F Ubuntu port's
  `mainline/wrapper/`): LK boot wrapper that hands the mainline kernel its own
  DTB while keeping the stock DTB for MediaTek LK.
- `mkbootimg.py` (Apache-2.0, Android Open Source Project): Android boot image
  packer used by `make-boot.sh`. Original from `system/tools/mkbootimg`,
  copied from the `uefi-merlinx` reference copy.
- `lpunpack.py` (GPL-2.0-or-later, from the SM-A137F Ubuntu port's `tools/`,
  author chelovechishee): lists or extracts logical partitions from a raw
  Android `super` image.
- `extract_stock_dtb.py` (GPL-2.0-or-later, this project): pulls the stock
  DTB from a stock TB310XU `boot.img`.
- `convert_ft8201ab_fw.py` (GPL-2.0-or-later, this project): converts
  Lenovo's FocalTech firmware C array (`FT8201AB_*_TM_*.i` from the GPL kernel
  source release) into `ft8201ab_tm.bin`.
- `build-tools.sh` (GPL-2.0-or-later, this project): builds
  `rootfs-overlay/usr/local/sbin/tb310xu-mdinit` and `bin/lpmap` with
  `aarch64-linux-gnu-gcc`.

The prebuilt binaries `tb310xu-mdinit`, `bin/lpmap` and `bin/busybox` are not
tracked in git. `build-ubuntu-noble.sh` runs `build-tools.sh` automatically
when the aarch64 compiler outputs are missing, and `fetch-busybox.sh` fetches
the unmodified Ubuntu 24.04 `busybox-static` binary (GPL-2.0; source package
`busybox` in the Ubuntu archive).

Keep the `SPDX-License-Identifier` headers and this notice when rebuilding or
redistributing.
