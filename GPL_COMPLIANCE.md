# GPL and source-compliance notes

This file maps every component of the TB310XU Ubuntu port to its source and
license, and lists the checks to run before publishing images or binaries.

## Published source repositories

- Kernel (Linux 7.3 plus TB310XU board support, GPL-2.0-only):
  <https://github.com/windowskey02/linux-7.3-tb310xu>
  Current `master` at publication: `337f3a4dcdf30fcfe9a8d306a3ae472b243cef7a`
- Userspace build scripts, rootfs overlay, services, helper sources,
  firmware extraction tools and camera patches (GPL-2.0-or-later unless noted):
  <https://github.com/windowskey02/tb310xu-ubuntu>

The kernel repository contains the exact tree built for the flashed
`7.3.0-tb310xu+` kernel. The full kernel `.config` and Kconfig fragment are
in this repository at `config/tb310xu-linux-7.3.config` and
`tb310xu.fragment`.

## Components and sources

| Component | License | Source / notes |
|-----------|---------|----------------|
| Linux kernel (`7.3.0-tb310xu+`, boot image) | GPL-2.0-only | <https://github.com/windowskey02/linux-7.3-tb310xu>; build notes in `README.tb310xu.md`; config and fragment in this repository. |
| Kernel board tool `tb310xu-mdinit` (installed as `/usr/local/sbin/tb310xu-mdinit`) | GPL-2.0-or-later | `tools/a13-mdinit.c`, from the SM-A137F Ubuntu port; built by `tools/build-tools.sh`. |
| `lpmap` helper (`bin/lpmap`) | GPL-2.0-or-later | `tools/a13-lpmap.c`; built by `tools/build-tools.sh`. |
| Boot wrapper `wrapper.S` | GPL-2.0-or-later | `tools/wrapper.S`, from the SM-A137F Ubuntu port's `mainline/wrapper/` by chelovechishee, included with its SPDX header and attribution. |
| Boot image packer `mkbootimg.py` | Apache-2.0 | `tools/mkbootimg.py`, Android Open Source Project, copied from the `uefi-merlinx` reference copy. |
| `avbtool.py` | MIT | `bin/avbtool.py`, Android Open Source Project, unmodified. |
| `lpunpack.py` | GPL-2.0-or-later | `tools/lpunpack.py`, from the SM-A137F Ubuntu port by chelovechishee. |
| `extract_stock_dtb.py`, `convert_ft8201ab_fw.py`, `extract-firmware.sh` | GPL-2.0-or-later | This repository. |
| Initramfs scripts (`initramfs-ubuntu/init`, `initramfs-stage1/init`) | GPL-2.0-or-later | This repository. |
| Rootfs build script, services and scripts (`build-ubuntu-noble.sh`, `make-boot.sh`, `rootfs-overlay/`) | GPL-2.0-or-later | This repository. |
| GNOME Initial Setup first-boot flow | Ubuntu package + GPL-2.0-or-later helper | `gnome-initial-setup` is an unmodified Ubuntu package; `rootfs-overlay/etc/gnome-initial-setup/vendor.conf` skips Ubuntu Pro/telemetry pages, and `tb310xu-first-login-done` (adapted from the SM-A137F port's `gis-done`) suppresses Ubuntu's duplicate first-login wizard. |
| `tb310xu-lte`, `tb310xu-lte-up`, `tb310xu-lte-toggle`, `tb310xu-modem-seed`, `tb310xu-bt-addr.sh`, GNOME extension `tb310xu-lte@tb310xu.local` | GPL-2.0-or-later | `rootfs-overlay/` in this repository. |
| Ubuntu 24.04 userland packages in the rootfs image | their respective licenses (GPL, LGPL, MIT, ...) | Ubuntu archive source packages; link to Ubuntu's source package pages. |
| libcamera (0.7.0-1ubuntu2 plus MT6768/A13/TB310XU patches) | LGPL-2.1-or-later | Patches in `camera/patches/`, build script `camera/build-camera.sh`; upstream source package `libcamera 0.7.0-1ubuntu2`, fetched by the script from the Ubuntu archive. |
| PipeWire (1.0.5 plus libcamera 0.7 compatibility patch) | MIT | Patch in `camera/patches/pipewire-1.0.5-libcamera-0.7.patch`; source package `pipewire 1.0.5-1ubuntu3.3`, fetched by `camera/build-camera.sh`. |
| GNOME Snapshot and other apps | GPL/LGPL/MIT as shipped by Ubuntu | Ubuntu source packages; A13 project's gnome-snapshot patches were not modified or shipped here. |
| Mozilla Firefox native .deb | MPL-2.0 | Installed from `packages.mozilla.org`; not modified. |
| BusyBox (`bin/busybox`) | GPL-2.0 | Unmodified Ubuntu 24.04 `busybox-static` `1:1.36.1-6ubuntu3.1` arm64, fetched by `fetch-busybox.sh`; source package `busybox` in the Ubuntu archive (built with Ubuntu's package configuration). |

The SM-A137F Ubuntu port (<https://github.com/chelovechishee/sm-a137f-ubuntu>)
is the origin of the modem tool, lpmap, the boot wrapper, the MT6768 camera
patches and much of the kernel work. Keep its attribution and license notices.

## Proprietary firmware and device-unique data

These files are not GPL code and are NOT redistributed in either repository:

- MediaTek Wi-Fi/BT firmware: `WIFI_RAM_CODE_soc1_0_1a_1.bin`,
  `soc1_0_patch_mcu_1a_1_hdr.bin`, `soc1_0_ram_bt_1a_1_hdr.bin`,
  `soc1_0_ram_mcu_1a_1_hdr.bin`, `soc1_0_ram_wifi_1a_1_hdr.bin`,
  `WMT_SOC.cfg`, `BT_FW.cfg`
- Audio firmware: `aw88395_acf.bin` (vendor name `aw883xx_acf.bin`)
- Touch firmware: `focaltech/ft8201ab_tm.bin` (converted from Lenovo's
  GPL kernel source package C array `FT8201AB_*_TM_*.i`)
- Stock LK DTB: `vendor/stock_boot_dtb.dtb`, extracted from the stock
  `boot.img`

Users extract them into the git-ignored `vendor/` directory with
`./extract-firmware.sh /path/to/TB310XU_*_ROW /path/to/tb310xu_opensource_*.tar.gz`.
`build-ubuntu-noble.sh` then copies `vendor/firmware/` into the rootfs image
locally. The public repositories contain no firmware binaries and no
device-unique `bt_nvram.bin`; each device gets its Bluetooth address from its
own `nvdata` partition at boot via `tb310xu-bt-addr.sh`.

## Pre-upload checklist

- [x] The flashed kernel's exact source is published (tree at
      `337f3a4dcdf30fcfe9a8d306a3ae472b243cef7a`) with config and fragment.
- [x] libcamera's patched source is published (`camera/patches/` and
      `camera/build-camera.sh`); no binary-only camera stack is shipped.
- [x] `a13-mdinit.c` and `a13-lpmap.c` sources are in `tools/`.
- [x] `wrapper.S`, `mkbootimg.py`, `lpunpack.py` and BusyBox notes/source
      instructions are included in `tools/` and `fetch-busybox.sh`.
- [x] No `bt_nvram.bin`, Wi-Fi credentials, SSH host keys, IMEI/IMSI/MAC or
      other device-specific data are baked into a public image or repo.
- [x] Proprietary firmware is not redistributed; extraction instructions are
      in `README.md`, `extract-firmware.sh` and this file. No claim is made
      that it is GPL.
- [x] Attribution to the SM-A137F project is kept in the README, tools and
      patch headers.
- [x] The XDA post links the source repositories and states the known issues
      (see `README.md` and `TESTING.md`).
