# Lenovo Tab M9 (TB310XU) Ubuntu 24.04

Mainline Linux 7.3 plus an Ubuntu 24.04 (noble) GNOME rootfs for the Lenovo
Tab M9, model TB310XU (MediaTek MT6768 / MT8786V-CT).

- Kernel source: <https://github.com/windowskey02/linux-7.3-tb310xu>
- Userspace, build scripts, services and patches (this repository):
  <https://github.com/windowskey02/tb310xu-ubuntu>

## Image defaults

| Item | Value |
|------|-------|
| User | `tb310xu` |
| Password | `ubuntu` (change it after first login) |
| Groups | `sudo video audio input plugdev netdev dialout bluetooth` |
| Root | password locked, `PermitRootLogin no` |
| SSH | enabled, password login for non-root users, host keys generated on first boot |
| Desktop | gdm3 + GNOME, graphical target |
| USB gadget | RNDIS `172.16.42.1` and ACM `/dev/ttyGS0` |
| Kernel | mainline 7.3, `7.3.0-tb310xu+` |
| Rootfs | 8 GiB ext4 (label `ubuntu`), resized to fill userdata on first boot |

Nothing personal or device-unique is baked in: no Wi-Fi credentials, no SSH
host keys, no Bluetooth NVRAM, no IMEI/IMSI/MAC dumps. Bluetooth address
configuration and SSH host keys are created at boot from the device itself.

## What is included

- Display: 800x1340 MIPI DSI panel, backlight, brightness control.
- Touch: FT8201AB SPI touchscreen with multitouch.
- Audio: dual AW88166 stereo speakers, internal mic, wired and Bluetooth audio.
- Wi-Fi: mt7615/mt76 with Mediatek CONNSYS firmware loading.
- Bluetooth: btmtk with the factory address pulled from `nvdata`.
- Cellular: MT6768 MD1 modem via CCCI (`ccmni0`), LTE data bring-up
  (`tb310xu-lte up` / `down` / `status`), and a GNOME quick settings Mobile
  Data toggle.
- Storage: eMMC root with first-boot resize, microSD slot.
- USB: gadget RNDIS + ACM, and OTG host dual-role with fusb302 and
  bq25890/SC89890H charging.
- Desktop: GNOME, Firefox (Mozilla apt repo), Files, Text Editor, VLC, Image
  Viewer, Document Viewer, Archive Manager, Settings, GNOME Software.
- zram: 2 GiB LZ4 swap enabled by `tb310xu-zram.service` (the kernel has zram
  built in, so the distro `zramswap.service` is masked by the build).

The camera drivers and raw V4L2 capture work, but the patched libcamera 0.7.0
and PipeWire camera plugin are not baked into the default image. Sources,
patches and `camera/build-camera.sh` are included for building and installing
that stack separately. See `camera/README.md`.

Known limitations:

- Data only cellular; there is no voice call or SMS stack.
- GNSS, accelerometer, magnetometer and ambient light sensor are not wired up.
- Custom image without OTA updates; bootloader unlock is required.
- The `tb310xu-lte down` command only removes routes and brings the host
  interface down. It never sends `AT+CGACT=0,1`, which wedges the MT6768 data
  path until reboot.

## Repository layout

| Path | Purpose |
|------|---------|
| `build-ubuntu-noble.sh` | builds the Ubuntu 24.04 arm64 rootfs ext4 and tarball |
| `make-boot.sh` | packs the boot image with the mainline kernel and stock LK DTB |
| `extract-firmware.sh` | extracts proprietary firmware and stock DTB from your own stock files |
| `fetch-busybox.sh` | fetches the unmodified Ubuntu `busybox-static` binary for the initramfs |
| `rootfs-overlay/` | services, scripts, GNOME extension, udev and NetworkManager configs |
| `initramfs-ubuntu/`, `initramfs-stage1/` | boot initramfs and bring-up initramfs sources |
| `config/tb310xu-linux-7.3.config` | exact kernel `.config` used for the flashed kernel |
| `tb310xu.fragment` | Kconfig fragment used to generate the kernel config |
| `camera/` | libcamera and PipeWire patches plus build script |
| `tools/` | GPL helper sources, boot wrapper, mkbootimg and extraction tools |
| `bin/avbtool.py` | AOSP avbtool, used to add the AVB hash footer to the boot image |
| `vendor/` | local git-ignored firmware and stock DTB extracted by the user |
| `GPL_COMPLIANCE.md` | license and source-compliance map |
| `TESTING.md` | full test checklist and image hygiene checks |

## Building from source

The build was developed on Ubuntu 24.04. You need about 15 GiB free disk
space (kernel build, rootfs tree, ext4 image and tarball).

### 1. Install host dependencies

On the build host (Ubuntu 24.04 x86_64 or arm64):

```sh
sudo apt-get install -y \
  build-essential gcc-aarch64-linux-gnu device-tree-compiler \
  debootstrap e2fsprogs cpio gzip python3 curl tar xz-utils bzip2 \
  android-sdk-libsparse-utils qemu-user-static
```

`qemu-user-static` and binfmt support are needed for running the arm64
chroot during the rootfs build on an x86_64 host. For `extract-firmware.sh`,
`simg2img` comes from `android-sdk-libsparse-utils`.

### 2. Clone both repositories side by side

```sh
mkdir -p ~/tb310xu-work && cd ~/tb310xu-work
git clone https://github.com/windowskey02/linux-7.3-tb310xu.git
git clone https://github.com/windowskey02/tb310xu-ubuntu.git
cd tb310xu-ubuntu
```

By default both scripts use the parent directory of this repository as their
working base and write outputs to `../out` (override with `TB310XU_BASE`).

### 3. Extract firmware from your own stock files

Proprietary firmware is not redistributed in either repository. `vendor/` is
git-ignored. You need:

1. The stock Lenovo TB310XU firmware package (`TB310XU_*_ROW`, containing
   `image/super.img` and `image/boot.img`).
2. Lenovo's published TB310XU GPL kernel source tarball
   (`tb310xu_opensource_*.tar.gz`), which contains the FocalTech FT8201AB
   touch firmware as `FT8201AB_*_TM_*.i`.

Run:

```sh
./extract-firmware.sh /path/to/TB310XU_*_ROW /path/to/tb310xu_opensource_*.tar.gz
```

This fills `vendor/firmware/` (MediaTek Wi-Fi/BT, audio and touch firmware)
and `vendor/stock_boot_dtb.dtb` (the DTB that MediaTek LK expects in the boot
image). It uses `tools/lpunpack.py`, `tools/extract_stock_dtb.py` and
`tools/convert_ft8201ab_fw.py`. If `super.img` is sparse, install
`android-sdk-libsparse-utils` for `simg2img`.

### 4. Build helper binaries and fetch BusyBox

```sh
./tools/build-tools.sh
./fetch-busybox.sh
```

`build-tools.sh` builds `rootfs-overlay/usr/local/sbin/tb310xu-mdinit` and
`bin/lpmap` from the GPL sources in `tools/`. `fetch-busybox.sh` downloads the
unmodified Ubuntu 24.04 `busybox-static` binary into `bin/busybox`. If either
output is missing later, `build-ubuntu-noble.sh` builds the helpers
automatically; `make-boot.sh` prints a reminder for BusyBox.

### 5. Build the Ubuntu 24.04 rootfs image

```sh
sudo ./build-ubuntu-noble.sh
```

Outputs:

- `../out/ubuntu-24.04-noble-tb310xu.ext4` (flash to `userdata`)
- `../out/ubuntu-24.04-noble-tb310xu.tar.gz`

The script runs debootstrap, installs the desktop, copies `rootfs-overlay/`,
installs the firmware from `vendor/firmware/`, enables the services and
generates the dconf database for the GNOME extension.

### 6. Build the kernel and boot image

From `~/tb310xu-work`:

```sh
U=$PWD/tb310xu-ubuntu
K=$PWD/linux-7.3-tb310xu
O=$PWD/out/linux-7.3
mkdir -p "$O"
cp "$U/config/tb310xu-linux-7.3.config" "$O/.config"
make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
  Image mediatek/mt6768-lenovo-tb310xu.dtb
```

Then pack the boot image and add the AVB hash footer:

```sh
cd "$U"
./make-boot.sh
cp ../out/boot_tb310xu_noble.img ../out/boot_tb310xu_noble_avb.img
python3 bin/avbtool.py add_hash_footer \
  --image ../out/boot_tb310xu_noble_avb.img \
  --partition_name boot --partition_size 33554432 --algorithm NONE
```

### 7. Flash

Reboot the tablet to the bootloader (from Android use `adb reboot bootloader`,
or hold Volume Down + Power), then:

```sh
fastboot flash boot_a ../out/boot_tb310xu_noble_avb.img
fastboot -S 100M flash userdata ../out/ubuntu-24.04-noble-tb310xu.ext4
fastboot reboot
```

Do not use `fastboot boot` on this LK version. Flash `boot_a` with the 32 MiB
AVB image generated above. Flashing userdata erases the tablet's Android data.

## First boot

1. The tablet boots to gdm3. Log in as `tb310xu` with password `ubuntu`.
2. Change the password: `passwd`.
3. Connect Wi-Fi in GNOME Settings. Bluetooth and LTE initialize through
   their systemd services.
4. Open GNOME quick settings: the "Mobile Data" toggle controls the LTE data
   connection. From a terminal you can also run `tb310xu-lte status`,
   `tb310xu-lte up`, `tb310xu-lte down` and `tb310xu-lte toggle`.
5. Over USB, the gadget provides SSH at `tb310xu@172.16.42.1` (password
   `ubuntu`) and a serial console on `/dev/ttyGS0`. SSH host keys are
   generated on first boot.

## GNOME extension

`rootfs-overlay/etc/dconf/db/local.d/00-tb310xu-lte` enables
`tb310xu-lte@tb310xu.local` for all users through system dconf
(`enabled-extensions`). The extension adds the Mobile Data quick settings
toggle, runs `sudo -n /usr/local/sbin/tb310xu-lte <action>` and refreshes its
state every 10 seconds.

## License and source compliance

This project is GPL-2.0-or-later. The kernel is GPL-2.0-only. Third-party
sources and licenses are listed in `GPL_COMPLIANCE.md`, including the
SM-A137F Ubuntu port (<https://github.com/chelovechishee/sm-a137f-ubuntu>)
which is the origin of the MT6768 board tool, lpmap, camera patches and much
of the kernel work.

Proprietary firmware blobs are not part of either repository. See
`GPL_COMPLIANCE.md` for the full component list and `TESTING.md` for the test
and image hygiene checklist.
