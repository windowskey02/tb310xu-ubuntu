#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build a minimal Ubuntu 24.04 (Noble Numbat) ARM64 rootfs for Lenovo Tab M9 (TB310XU)
# Produces (under $TB310XU_BASE/out, default: repository root/out):
#   out/ubuntu-24.04-noble-tb310xu.ext4   (flashable to userdata)
#   out/ubuntu-24.04-noble-tb310xu.tar.gz
#
# Must be run with sudo (debootstrap + chroot + mount -o loop).
# Proprietary firmware is read from ./vendor/firmware (git-ignored); create it
# with ./extract-firmware.sh before building.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
	echo "Please run with sudo: sudo $0" >&2
	exit 1
fi

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BASE=${TB310XU_BASE:-$(cd "$HERE/.." && pwd)}
OVERLAY="$HERE/rootfs-overlay"
VENDOR_FW="$HERE/vendor/firmware"
ROOTFS="$BASE/out/rootfs-noble"
OUT_EXT4="$BASE/out/ubuntu-24.04-noble-tb310xu.ext4"
OUT_TAR="$BASE/out/ubuntu-24.04-noble-tb310xu.tar.gz"
IMG_SIZE_MB=8192

# Build aarch64 helper binaries from the GPL sources if they are not present.
if [ ! -x "$OVERLAY/usr/local/sbin/tb310xu-mdinit" ] || [ ! -x "$HERE/bin/lpmap" ]; then
	echo "=== Building tb310xu-mdinit and lpmap from tools/ ==="
	"$HERE/tools/build-tools.sh"
fi

# Verify required proprietary firmware is present (never stored in git).
missing=0
for f in WIFI_RAM_CODE_soc1_0_1a_1.bin soc1_0_patch_mcu_1a_1_hdr.bin \
	soc1_0_ram_bt_1a_1_hdr.bin soc1_0_ram_mcu_1a_1_hdr.bin \
	soc1_0_ram_wifi_1a_1_hdr.bin WMT_SOC.cfg BT_FW.cfg \
	aw88395_acf.bin focaltech/ft8201ab_tm.bin; do
	[ -f "$VENDOR_FW/$f" ] || { echo "MISSING firmware: $VENDOR_FW/$f" >&2; missing=1; }
done
if [ "$missing" -ne 0 ]; then
	echo "Run ./extract-firmware.sh with your stock TB310XU package and Lenovo kernel source tarball first." >&2
	exit 1
fi

mkdir -p "$BASE/out"
if [ "${SKIP_DEBOOTSTRAP:-0}" != "1" ]; then
rm -rf "$ROOTFS" "$OUT_EXT4"

echo "=== [1/5] debootstrap Ubuntu 24.04 (noble) arm64 (IPv4 forced) ==="
# Work around broken IPv6 routing to ports.ubuntu.com by forcing wget -4 for debootstrap
WGET4_BIN=$(mktemp -d)
cat > "$WGET4_BIN/wget" <<'WEOF'
#!/bin/sh
exec /usr/bin/wget -4 "$@"
WEOF
chmod 755 "$WGET4_BIN/wget"
PATH="$WGET4_BIN:$PATH" debootstrap --arch=arm64 --variant=minbase --components=main,universe \
	--include=systemd,systemd-sysv,libpam-systemd,dbus,udev,sudo,openssh-server,iproute2,iputils-ping,kmod,ca-certificates,curl,wget,nano,htop,less,e2fsprogs,parted,usbutils,i2c-tools,kbd,console-setup,locales,tzdata,busybox-static,udhcpd,network-manager,zram-tools \
	noble "$ROOTFS" http://ports.ubuntu.com/ubuntu-ports/
rm -rf "$WGET4_BIN"
else
echo "=== [1/5] Reusing existing $ROOTFS (fixing polkitd/logind via apt) ==="
rm -f "$OUT_EXT4"
fi

echo "=== [2/5] Configure apt sources, hostname, fstab, user ==="
cat > "$ROOTFS/etc/apt/sources.list" <<'EOF'
deb http://ports.ubuntu.com/ubuntu-ports/ noble main restricted universe multiverse
deb http://ports.ubuntu.com/ubuntu-ports/ noble-updates main restricted universe multiverse
deb http://ports.ubuntu.com/ubuntu-ports/ noble-security main restricted universe multiverse
EOF

echo "tb310xu" > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/hosts" <<'EOF'
127.0.0.1	localhost
127.0.1.1	tb310xu
::1		localhost ip6-localhost ip6-loopback
EOF

cat > "$ROOTFS/etc/fstab" <<'EOF'
/dev/mmcblk0p48	/	ext4	defaults,noatime,errors=remount-ro	0	1
EOF

# Replace host systemd-resolved stub (127.0.0.53) with working public resolvers;
# NetworkManager (dns=default) will update this cleanly on DHCP once booted.
rm -f "$ROOTFS/etc/resolv.conf"
cat > "$ROOTFS/etc/resolv.conf" <<'EOF'
nameserver 1.1.1.1
nameserver 8.8.8.8
EOF

# Force IPv4 for apt (works around broken IPv6 routing to ports.ubuntu.com)
mkdir -p "$ROOTFS/etc/apt/apt.conf.d"
cat > "$ROOTFS/etc/apt/apt.conf.d/99force-ipv4" <<'EOF'
Acquire::ForceIPv4 "true";
EOF

# Copy TB310XU rootfs overlay (services, scripts, Mozilla apt repo, udev/NM configs)
if [ -d "$OVERLAY" ]; then
	echo "=== Copying TB310XU rootfs-overlay into image ==="
	cp -a --no-preserve=ownership "$OVERLAY/." "$ROOTFS/"
	chown root:root "$ROOTFS"
	chmod 755 "$ROOTFS"/usr/local/sbin/* "$ROOTFS"/usr/local/bin/* "$ROOTFS"/usr/lib/systemd/system-sleep/* 2>/dev/null || true
	chmod 440 "$ROOTFS"/etc/sudoers.d/* 2>/dev/null || true
fi

# Install proprietary firmware from the local, git-ignored vendor tree.
echo "=== Copying TB310XU vendor firmware into image ==="
mkdir -p "$ROOTFS/usr/lib/firmware"
cp -a --no-preserve=ownership "$VENDOR_FW/." "$ROOTFS/usr/lib/firmware/"
chown -R root:root "$ROOTFS/usr/lib/firmware"
find "$ROOTFS/usr/lib/firmware" -type f -exec chmod 644 {} +

# Ensure no Wi-Fi passwords, SSH host keys, or device-unique BT NVRAM are baked in
rm -f "$ROOTFS/etc/NetworkManager/system-connections/"* \
      "$ROOTFS/etc/ssh/ssh_host_"* \
      "$ROOTFS/lib/firmware/mediatek/mt6768/bt_nvram.bin"

# Bind mounts for chroot config
mount --bind /dev "$ROOTFS/dev"
mount --bind /proc "$ROOTFS/proc"
mount --bind /sys "$ROOTFS/sys"
cleanup() {
	umount -lf "$ROOTFS/dev" 2>/dev/null || true
	umount -lf "$ROOTFS/proc" 2>/dev/null || true
	umount -lf "$ROOTFS/sys" 2>/dev/null || true
}
trap cleanup EXIT

chroot "$ROOTFS" /bin/bash -e <<'CHROOT'
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::ForceIPv4=true update
if ! dpkg -s libpam-systemd >/dev/null 2>&1; then
	apt-get -o Acquire::ForceIPv4=true -y install --no-install-recommends \
		libpam-systemd systemd systemd-sysv systemd-dev libsystemd0 libsystemd-shared udev libudev1
	apt-get -o Acquire::ForceIPv4=true -y --fix-broken install
	dpkg --configure -a
fi

# Install GNOME desktop, Firefox (from Mozilla apt repo), essentials, and LTE/Wi-Fi/BT utils
apt-get -o Acquire::ForceIPv4=true -y install --no-install-recommends \
	ubuntu-desktop-minimal gdm3 gnome-shell gnome-terminal nautilus \
	gnome-control-center gnome-settings-daemon gnome-software gnome-tweaks \
	network-manager-gnome firefox \
	gnome-text-editor vlc eog evince file-roller unzip p7zip-full alsa-utils dconf-cli \
	modemmanager libqmi-utils libmbim-utils mobile-broadband-provider-info \
	wpasupplicant iw rfkill bluez bluez-tools \
	pipewire pipewire-pulse wireplumber libspa-0.2-bluetooth

apt-get clean
rm -rf /var/lib/apt/lists/*

locale-gen en_US.UTF-8 || true
update-locale LANG=en_US.UTF-8 || true

# Lock root password and disable root SSH login
passwd -l root || true
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config

# Create default user tb310xu with password ubuntu
if ! id tb310xu >/dev/null 2>&1; then
	GRPS=""
	for g in sudo video audio input plugdev netdev dialout bluetooth; do
		getent group "$g" >/dev/null && GRPS="${GRPS:+$GRPS,}$g"
	done
	useradd -m -s /bin/bash -G "$GRPS" tb310xu
fi
echo "tb310xu:ubuntu" | chpasswd

systemctl enable ssh || true
systemctl enable gdm3 || true
systemctl enable NetworkManager || true
systemctl enable ModemManager || true
systemctl enable bluetooth || true
systemctl set-default graphical.target || true

# Enable the TB310XU Mobile Data quick settings extension for all users
dconf update || true

# Skip slow network wait-online during boot
systemctl disable NetworkManager-wait-online.service 2>/dev/null || true
systemctl mask systemd-networkd-wait-online.service 2>/dev/null || true
# zram-tools' zramswap.service modprobes zram even though our kernel has it
# built in; tb310xu-zram.service owns zram0, so mask the duplicate unit.
systemctl mask zramswap.service 2>/dev/null || true
# Fast clean journal limit
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=64M\n' > /etc/systemd/journald.conf.d/size.conf
CHROOT

echo "=== [3/5] Configure systemd services, apt pin, journal ==="
# Pin stock Ubuntu kernel packages so apt never overwrites our mainline 7.3 boot setup
mkdir -p "$ROOTFS/etc/apt/preferences.d"
cat > "$ROOTFS/etc/apt/preferences.d/99-no-stock-kernel" <<'EOF'
Package: linux-image-* linux-headers-* linux-modules-* linux-generic* linux-virtual*
Pin: release *
Pin-Priority: -1
EOF

# Unmask & enable services inside rootfs (plus serial getty on ttyGS0 + clean console font)
mkdir -p "$ROOTFS/etc/systemd/system/multi-user.target.wants" "$ROOTFS/etc/systemd/system/getty.target.wants"
for svc in \
	tb310xu-usb-gadget.service \
	tb310xu-resize.service \
	tb310xu-audio.service \
	tb310xu-connsys.service \
	tb310xu-bt-addr.service \
	tb310xu-modem.service \
	tb310xu-lte.service \
	tb310xu-zram.service \
	tb310xu-filecaps.service \
	tb310xu-ssh-hostkeys.service; do
	if [ -f "$ROOTFS/etc/systemd/system/$svc" ]; then
		ln -sf "/etc/systemd/system/$svc" "$ROOTFS/etc/systemd/system/multi-user.target.wants/$svc"
	fi
done
if [ -f "$ROOTFS/etc/systemd/system/tb310xu-first-user.path" ]; then
	ln -sf /etc/systemd/system/tb310xu-first-user.path "$ROOTFS/etc/systemd/system/multi-user.target.wants/tb310xu-first-user.path"
fi
ln -sf /usr/lib/systemd/system/serial-getty@.service "$ROOTFS/etc/systemd/system/getty.target.wants/serial-getty@ttyGS0.service"

# Auto-login tb310xu on tty1 as a fallback prompt
mkdir -p "$ROOTFS/etc/systemd/system/getty@tty1.service.d"
cat > "$ROOTFS/etc/systemd/system/getty@tty1.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin tb310xu --noclear %I $TERM
EOF

# Unmount binds before archiving/imaging
cleanup
trap - EXIT

# Strip build-only logs/caches. debootstrap's bootstrap.log records the host
# build path; none of these belong in a distributed image.
rm -f "$ROOTFS"/var/log/bootstrap.log \
	"$ROOTFS"/var/log/apt/history.log "$ROOTFS"/var/log/apt/term.log \
	"$ROOTFS"/var/log/apt/eipp.log.xz "$ROOTFS"/var/log/dpkg.log \
	"$ROOTFS"/var/log/alternatives.log "$ROOTFS"/var/log/fontconfig.log
rm -rf "$ROOTFS"/var/log/apt "$ROOTFS"/var/log/dist-upgrade \
	"$ROOTFS"/root/.cache "$ROOTFS"/root/.ssh "$ROOTFS"/home/tb310xu/.cache

echo "=== [4/5] Create tar.gz archive ==="
tar -C "$ROOTFS" --numeric-owner -czf "$OUT_TAR" .

echo "=== [5/5] Create ${IMG_SIZE_MB} MiB ext4 image (label: ubuntu) ==="
truncate -s "${IMG_SIZE_MB}M" "$OUT_EXT4"
mkfs.ext4 -F -L ubuntu -d "$ROOTFS" "$OUT_EXT4"

# Give ownership back to normal user
if [ -n "${SUDO_USER:-}" ]; then
	chown "$SUDO_USER:$SUDO_USER" "$OUT_TAR" "$OUT_EXT4"
fi
ls -lh "$OUT_TAR" "$OUT_EXT4"
echo "DONE! Next: flash boot_tb310xu_noble_avb.img to boot_a and ubuntu-24.04-noble-tb310xu.ext4 to userdata."
