# Camera stack for the TB310XU on Ubuntu 24.04

The tablet has two MIPI CSI-2 raw sensors, both driven by mainline drivers in
the TB310XU kernel tree (`linux-7.3-tb310xu`):

| Camera | Sensor | I2C | Link | Max frame |
|--------|--------|-----|------|-----------|
| Rear   | Samsung S5K4H7YX | bus 2, 7-bit `0x10` | 4 lanes, 700 Mbit/s/lane, CSI2 | 3264x2448 |
| Front  | SmartSens SC202CS | bus 4, 7-bit `0x36` | 1 lane, 864 Mbit/s, CSI1 | 1600x1200 |

The kernel exposes `/dev/video0` (driver `mtk-cam-mt6768`) with two inputs
(`1 = CSI1: sc202cs`, `2 = CSI2: s5k4h7yx`) and raw `MBgA` (MediaTek packed
10-bit Bayer) frames. The sensor drivers are
`drivers/media/i2c/s5k4h7yx.c` and `drivers/media/i2c/sc202cs.c`; the capture
driver is `drivers/media/platform/mediatek/cam-mt6768/mtk_cam_mt6768.c`.

## Why Ubuntu 24.04's stock camera stack does not work

Ubuntu 24.04 ships libcamera 0.2.0. Its `SimplePipelineHandler` only accepts a
short list of drivers and has no software ISP, so it does not bind
`mtk-cam-mt6768` and GNOME Snapshot / PipeWire report that there is no camera.
The older `pinhole` app uses GStreamer's `v4l2src`, which sees only the raw
Bayer formats and cannot display them.

## What this directory contains

The patches are a stack on top of the Ubuntu 26.04 libcamera source package
`0.7.0-1ubuntu2` (libcamera 0.7.0):

- `patches/libcamera-a13-mt6768.patch`: MT6768 CAMSV support in the simple
  pipeline, MediaTek packed RAW10 in the software ISP, S5K4HAYX/S5KJN1
  helpers and tuning.
- `patches/libcamera-a13-camera2.patch`, `libcamera-a13-photo2.patch`,
  `libcamera-a13-params0.patch`: the rest of the A13 camera stack (AGC/AWB/AF
  and the still socket) from the same reference project.
- `patches/libcamera-tb310xu-sensors.patch`: this tablet's sensors,
  S5K4H7YX and SC202CS camera-sensor helpers and properties, and their
  software ISP tuning files.
- `patches/pipewire-1.0.5-libcamera-0.7.patch`: one compatibility fix needed
  to compile Ubuntu 24.04's PipeWire 1.0.5 libcamera SPA plugin against
  libcamera 0.7 (`Camera::properties()`'s `Model` is a `std::string_view` in
  0.7).
- `build-camera.sh`: fetches the Ubuntu source tarballs, applies the patches,
  builds libcamera 0.7.0 with meson and compiles `libspa-libcamera.so`.

The four `libcamera-a13-*.patch` files are taken from the
[SM-A137F Ubuntu port](https://github.com/chelovechishee/sm-a137f-ubuntu)
(`pkg/libcamera/`) by chelovechishee and are under libcamera's
LGPL-2.1-or-later license. The TB310XU sensor patch is released under the
same license as the libcamera code it modifies.

## Building

Run on an arm64 Ubuntu 24.04 system (the tablet itself or an arm64 chroot):

```sh
./camera/build-camera.sh
```

The dependency list is at the top of `build-camera.sh`. The build uses meson
with `-Dwerror=false`, the simple pipeline and software IPA only. It fetches
the upstream Ubuntu source tarballs itself and writes everything under
`out/camera`:

- `out/camera/stage/usr`: patched libcamera 0.7.0, `cam`, and the GStreamer
  plugin.
- `out/camera/libspa-libcamera.so`: patched PipeWire 1.0.5 SPA plugin.

Install the staged files into the target rootfs and place
`libspa-libcamera.so` in
`/usr/lib/aarch64-linux-gnu/spa-0.2/libcamera/`.

The software ISP needs `CONFIG_DMABUF_HEAPS=y`,
`CONFIG_DMABUF_HEAPS_SYSTEM=y` and the `70-tb310xu-dma-heap.rules` udev rule
from `rootfs-overlay/` so the `tb310xu` user can open `/dev/dma_heap/system`.

## Status

- The kernel drivers probe both sensors and raw V4L2 capture works.
- libcamera 0.7.0 with these patches builds and lists both cameras.
- The PipeWire plugin compiles against the patched libcamera.
- GNOME Snapshot is the intended app; `pinhole` does not handle raw sensors.
- The default image build does not install this camera stack, so test it
  after building and installing the stage above.

## Related sources and licenses

- Kernel drivers and DT changes: `linux-7.3-tb310xu` (GPL-2.0-only).
- libcamera: <https://libcamera.org/> (LGPL-2.1-or-later), Ubuntu source
  package `libcamera 0.7.0-1ubuntu2`.
- PipeWire: <https://pipewire.org/> (MIT), Ubuntu source package
  `pipewire 1.0.5-1ubuntu3.3`.

## Test commands (after installation)

```sh
cam -l
v4l2-ctl -d /dev/video0 --list-inputs
```
