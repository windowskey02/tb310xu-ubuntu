#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Build the patched libcamera 0.7.0 and PipeWire 1.0.5 libcamera SPA plugin
# for the TB310XU camera stack.  Runs natively on arm64 Ubuntu 24.04 (for
# example on the tablet itself, or in an arm64 chroot/container); files land
# in out/camera under TB310XU_BASE (default: repository root).
#
# Inputs fetched from the Ubuntu archive:
#   libcamera 0.7.0-1ubuntu2 source (orig tarball; Ubuntu resolute/main)
#   pipewire 1.0.5-1ubuntu3.3 source (orig tarball; Ubuntu noble/main)
#
# Build dependencies (Ubuntu 24.04 arm64):
#   sudo apt-get install -y build-essential meson ninja-build pkg-config \
#     libudev-dev libdrm-dev libdw-dev libevent-dev libgnutls28-dev \
#     libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libjpeg-dev \
#     libsdl2-dev libtiff-dev libyaml-dev python3-jinja2 python3-ply \
#     python3-yaml bzip2
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BASE=${TB310XU_BASE:-$(cd "$HERE/.." && pwd)}
OUT=${CAMERA_OUT:-$BASE/out/camera}
PATCHES="$HERE/patches"
ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
UBUNTU_PORTS=${UBUNTU_PORTS:-https://ports.ubuntu.com/ubuntu-ports}
LIBCAMERA_VER=0.7.0
PIPEWIRE_VER=1.0.5

if [ "$(uname -m)" != "aarch64" ]; then
	echo "Run this script on an arm64 Ubuntu 24.04 system (current: $(uname -m))." >&2
	exit 1
fi

for cmd in gcc g++ meson ninja pkg-config curl tar patch bzip2; do
	command -v "$cmd" >/dev/null 2>&1 || {
		echo "Missing build tool: $cmd (see the dependency list in $0)" >&2
		exit 1
	}
done

mkdir -p "$OUT/src" "$OUT/stage" "$OUT/pipewire-config"

fetch() {
	name=$1
	url=$2
	sha=$3
	if [ ! -f "$OUT/src/$name" ]; then
		echo "=== Fetching $name ==="
		curl -4fsSL "$url" -o "$OUT/src/$name.part"
		mv "$OUT/src/$name.part" "$OUT/src/$name"
	fi
	echo "$sha  $OUT/src/$name" | sha256sum -c - >/dev/null
}

fetch "libcamera_${LIBCAMERA_VER}.orig.tar.gz" \
	"$UBUNTU_PORTS/pool/main/libc/libcamera/libcamera_${LIBCAMERA_VER}.orig.tar.gz" \
	ebd90a3aa2ca87a39323ffb7a4f5bbf72090b43a2431133759620b63e982db87
fetch "pipewire_${PIPEWIRE_VER}.orig.tar.bz2" \
	"$UBUNTU_PORTS/pool/main/p/pipewire/pipewire_${PIPEWIRE_VER}.orig.tar.bz2" \
	d5e5f3d0b8460e5711c1571c500156fd61768ba55a062eaeb94356abdb955a56

if [ ! -d "$OUT/src/libcamera" ]; then
	echo "=== Unpacking libcamera ${LIBCAMERA_VER} ==="
	rm -rf "$OUT/src/libcamera" "$OUT/src/libcamera-v${LIBCAMERA_VER}-"*
	tar -C "$OUT/src" -xzf "$OUT/src/libcamera_${LIBCAMERA_VER}.orig.tar.gz"
	mv "$OUT/src"/libcamera-v"${LIBCAMERA_VER}"-* "$OUT/src/libcamera"
fi
cd "$OUT/src/libcamera"
for p in libcamera-a13-mt6768.patch libcamera-a13-camera2.patch \
	libcamera-a13-photo2.patch libcamera-a13-params0.patch \
	libcamera-tb310xu-sensors.patch; do
	if patch -p1 -R --dry-run -s < "$PATCHES/$p" >/dev/null 2>&1; then
		echo "already applied: $p"
	else
		echo "=== Applying $p ==="
		patch -p1 -s < "$PATCHES/$p"
	fi
done

echo "=== Configuring and building libcamera ${LIBCAMERA_VER} ==="
rm -rf "$OUT/build-libcamera" "$OUT/stage"
mkdir -p "$OUT/stage"
meson setup "$OUT/build-libcamera" "$OUT/src/libcamera" \
	--prefix=/usr --libdir="lib/$ARCH-linux-gnu" --buildtype=debug \
	-Dpipelines=simple -Dipas=simple -Dcam=enabled -Dgstreamer=enabled \
	-Dqcam=disabled -Dv4l2=disabled -Dandroid=disabled -Dpycamera=disabled \
	-Dlc-compliance=disabled -Ddocumentation=disabled -Dtracing=disabled \
	-Dlibunwind=disabled -Dwerror=false
ninja -C "$OUT/build-libcamera" -j"$(nproc)"
DESTDIR="$OUT/stage" meson install -C "$OUT/build-libcamera" --no-rebuild

if [ ! -d "$OUT/src/pipewire" ]; then
	echo "=== Unpacking pipewire ${PIPEWIRE_VER} ==="
	tar -C "$OUT/src" -xjf "$OUT/src/pipewire_${PIPEWIRE_VER}.orig.tar.bz2"
	mv "$OUT/src/pipewire-${PIPEWIRE_VER}" "$OUT/src/pipewire"
fi
cd "$OUT/src/pipewire"
if patch -p1 -R --dry-run -s < "$PATCHES/pipewire-1.0.5-libcamera-0.7.patch" >/dev/null 2>&1; then
	echo "already applied: pipewire-1.0.5-libcamera-0.7.patch"
else
	echo "=== Applying pipewire-1.0.5-libcamera-0.7.patch ==="
	patch -p1 -s < "$PATCHES/pipewire-1.0.5-libcamera-0.7.patch"
fi

cat > "$OUT/pipewire-config/config.h" <<'EOF'
#ifndef PIPE_WIRE_CONFIG_H
#define PIPE_WIRE_CONFIG_H
#define PACKAGE "pipewire"
#define VERSION "1.0.5"
#endif
EOF

echo "=== Building libspa-libcamera.so ==="
PKGCONF_DIR="$OUT/stage/usr/lib/$ARCH-linux-gnu/pkgconfig"
export PKG_CONFIG_PATH="$PKGCONF_DIR${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
LIBDIR="$OUT/stage/usr/lib/$ARCH-linux-gnu"
INC="-I$OUT/src/pipewire/spa/include -I$OUT/src/pipewire -I$OUT/pipewire-config -I$OUT/stage/usr/include"
CXXFLAGS="$(pkg-config --cflags libcamera) -fPIC -O2 -std=c++17 $INC"
CFLAGS="$(pkg-config --cflags libcamera) -fPIC -O2 $INC"
PWDIR="$OUT/src/pipewire/spa/plugins/libcamera"
OBJ="$OUT/pipewire-build"
rm -rf "$OBJ"
mkdir -p "$OBJ"
gcc $CFLAGS -c "$PWDIR/libcamera.c" -o "$OBJ/libcamera.o"
g++ $CXXFLAGS -c "$PWDIR/libcamera-manager.cpp" -o "$OBJ/libcamera-manager.o"
g++ $CXXFLAGS -c "$PWDIR/libcamera-device.cpp" -o "$OBJ/libcamera-device.o"
g++ $CXXFLAGS -c "$PWDIR/libcamera-source.cpp" -o "$OBJ/libcamera-source.o"
g++ -shared -o "$OUT/libspa-libcamera.so" "$OBJ"/*.o \
	-L"$LIBDIR" -Wl,-rpath-link,"$LIBDIR" \
	$(pkg-config --libs libcamera)

echo "DONE."
echo "  libcamera + cam: $OUT/stage/usr"
echo "  PipeWire plugin: $OUT/libspa-libcamera.so"
echo "Install the stage into the target rootfs (for example with cp -a) and put"
echo "libspa-libcamera.so in /usr/lib/$ARCH-linux-gnu/spa-0.2/libcamera/."
