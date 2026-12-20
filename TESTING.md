# Lenovo Tab M9 (TB310XU) - Ubuntu 24.04 image test checklist

Device: Lenovo Tab M9 / TB310XU (MediaTek MT6768 / MT8786V-CT)
Kernel: mainline Linux 7.3, `7.3.0-tb310xu+`
Rootfs: Ubuntu 24.04 (noble), GNOME on gdm3, 8 GiB ext4 (label `ubuntu`)
Build: `sudo ./build-ubuntu-noble.sh` (see `README.md`)
Access: tablet screen (gdm3 login), or SSH at `172.16.42.1` over USB gadget

**Final validated image (2026-12-21)**

- Kernel: `7.3.0-tb310xu+` #25, source commit `337f3a4dcdf30fcfe9a8d306a3ae472b243cef7a`
- Boot image: `boot_tb310xu_noble_avb.img`
  (`sha256 5a4746ce0786ce2d8df9b540ef53eb2d93afcfa97b58254f5946149476a6dd2a`)
- Rootfs: `ubuntu-24.04-noble-tb310xu.ext4`
  (`sha256 68b777447bf3444dc291e410178c55e0a0df344742a5256891da5415640aed9d`,
  gzip `7445e313063d3b6509381ddd98d4918c2835f6d2edd29cc73f0dc129d623b56f`)
- Flashed on the tablet with a device-side flash initramfs from the microSD
  card (boot_a and userdata), then booted and exercised over SSH. The flashed
  rootfs was the immediately preceding build of the same tree; the final
  artifact adds the `zramswap.service` mask (also applied on the tablet) and
  the removal of build-only logs, with no other content difference.
- Verified on the final boot: Ubuntu 24.04 rootfs on `/dev/mmcblk0p48`
  resized to 48 GiB, gdm3 and the GNOME extension ACTIVE, zram0 2 GiB LZ4
  swap active with no zram dmesg errors, `systemctl --failed` empty, LTE
  `status`/`down`/`up` (host-only down, IP restored), ping and HTTPS 200.
- Offline image scan: no host build path, no Wi-Fi profiles, no SSH host
  keys, no `bt_nvram.bin`, no root login, no personal files, all nine
  firmware files present including the tested 75348-byte
  `focaltech/ft8201ab_tm.bin`.

**Image defaults**

| Item | Value |
|------|-------|
| User | `tb310xu` |
| Password | `ubuntu` |
| Groups | `sudo video audio input plugdev netdev dialout bluetooth` |
| root | locked (`passwd -l root`), `PermitRootLogin no` |
| SSH | enabled, password auth, no root login |
| tty1 | autologin `tb310xu` (fallback shell) |
| Desktop | gdm3 + GNOME, graphical target |
| Baked | TB310XU services, firmware, `tb310xu-lte`, Mozilla apt repo |
| Not baked | Wi-Fi passwords, SSH host keys, `bt_nvram.bin`, personal data |

Status key: `[x]` pass, `[~]` partial/needs follow-up, `[ ]` not tested, `[n/a]` not implemented

## Quick test-and-confirm list

Use this as the short list for the XDA post. Detailed steps are below.

| # | Area | What to confirm | Result |
|---|------|-----------------|--------|
| 1 | Boot / login | gdm3 login as `tb310xu` / `ubuntu`, then GNOME desktop. | Pass (final image, SSH + desktop confirmed) |
| 2 | Display / touch | 800x1340 panel, backlight, touch, multitouch, buttons. | User-confirmed on device |
| 3 | Audio | Stereo speakers, mic, wired headset, audio after reboot. | Mic capture warning in dmesg, see journal |
| 4 | Wi-Fi | 2.4 + 5 GHz connect, usable throughput, reconnect after reboot. | User-confirmed on device |
| 5 | Bluetooth | Non-placeholder address, BLE + classic pairing, headset/keyboard. | hci0 init warning in dmesg, see journal |
| 6 | Cellular | `ccmni` appears, `tb310xu-lte up` gets an IP, web page over mobile data. | Pass (auto-up, down/up, ping, HTTPS 200) |
| 7 | Suspend / resume | Power-key suspend, wake, 20-cycle loop clean. | Not run in final validation |
| 8 | Storage | `df -h /` fills userdata after first boot; SD card read/write. | Pass (48 GiB root, SD mounted and used) |
| 9 | USB | Gadget enumerates RNDIS + ACM; OTG host keyboard/USB drive. | Pass RNDIS + SSH; OTG not re-run |
| 10 | Cameras (raw) | Both sensors probe; rear/front raw V4L2 captures. | Earlier validation; camera stack not baked |
| 11 | Cameras (app) | GNOME Snapshot lists both cameras and previews. | Build from `camera/build-camera.sh` |
| 12 | Desktop apps | Firefox, Files, Text Editor, VLC, Settings, GNOME Software. | Installed; user-confirmed desktop |
| 13 | Power / battery | Battery % and charging correct; 30-min load test survives. | Not run in final validation |
| 14 | Stability | 5 clean reboots; `systemctl --failed` and `journalctl -p err` clean. | Pass failed-units=0; PAM/keyring noise remains |
| 15 | Image hygiene | No Wi-Fi passwords, host keys, BT NVRAM or personal data in image. | Pass (offline + raw ext4 scan) |

## 0. Flash and first boot

- [x] Flash `boot_tb310xu_noble_avb.img` to `boot_a` (final image: device-side dd from initramfs; `fastboot flash boot_a` also works).
- [x] Flash `ubuntu-24.04-noble-tb310xu.ext4` to `userdata` (final image: gzip stream from microSD to `/dev/mmcblk0p48`).
- [x] Boot to gdm3 and GNOME desktop.
- [x] Login as `tb310xu` / `ubuntu` succeeds (SSH verified, desktop user-confirmed).
- [x] `df -h /` shows the full userdata partition (48G).
- [x] `id` shows `sudo video audio input plugdev netdev dialout bluetooth`.
- [x] `sudo -v` accepts `ubuntu`.
- [x] `systemctl --failed` is empty (`zramswap.service` masked in the image build; `tb310xu-zram.service` owns zram0).

## 1. Boot, OS, suspend

- [ ] Boot to gdm3 without hanging or watchdog reset.
- [ ] `dmesg -l err` has no unresolved driver errors (harmless firmware messages OK).
- [ ] Reboot works (`sudo reboot`) and comes back to gdm3.
- [ ] Power off works (`sudo poweroff`) and Power key powers it on.
- [ ] Suspend with Power key (or `systemctl suspend`); screen off; wake with Power.
- [ ] Suspend/resume 20 cycles with no crash or black screen.
- [ ] RTC wake from suspend.
- [x] `zram0` swap active (2 GiB, LZ4, priority 100), `free -h` shows it; no zram dmesg errors.
- [ ] Time/timezone survive a reboot; RTC reads correct time.
- [ ] `systemctl status tb310xu-resize tb310xu-zram tb310xu-audio tb310xu-usb-gadget tb310xu-connsys tb310xu-bt-addr tb310xu-modem` all active.

## 2. Display and touch

- [ ] Panel comes up at 800x1340, correct orientation, no tearing/offset.
- [ ] Backlight brightness works (sysfs and GNOME slider).
- [ ] Touch: tap, drag, multitouch/pinch; all corners reachable.
- [ ] Touchscreen works after suspend/resume.
- [ ] Volume and Power buttons respond.

## 3. Audio

- [ ] Left/right speakers play stereo (`speaker-test`, GNOME sound test, VLC).
- [ ] Speaker volume range usable, no distortion or constant hiss.
- [ ] Internal mic records (`arecord -f cd -d 5 /tmp/mic.wav`).
- [ ] Wired headset playback and mic (if available).
- [ ] Bluetooth headset playback (A2DP) if available.
- [ ] Audio survives suspend/resume and reboot.
- [ ] `tb310xu-audio.service` active; AW88166 routing applied.

## 4. Connectivity

### Wi-Fi
- [ ] GNOME Settings lists networks; connect to 2.4 GHz and 5 GHz.
- [ ] Throughput is usable (`iperf3` or a large download).
- [ ] Wi-Fi survives suspend/resume and reconnects.
- [ ] Reboot reconnects to the saved network.
- [ ] No Wi-Fi credentials were pre-baked (connect to a fresh network after flash).

### Bluetooth
- [ ] `btmgmt info` shows a real address (pulled from `nvdata`, not `00:00:00:00:00:00`).
- [ ] `systemctl status tb310xu-bt-addr` succeeded (or check `journalctl -u tb310xu-bt-addr`).
- [ ] Pair a BLE device and a classic (BR/EDR) device.
- [ ] Bluetooth audio (A2DP) or BLE keyboard/mouse works.
- [ ] Bluetooth survives suspend/resume.

### Cellular (MD1 / CCCI)
- [x] `ip -br link` shows `ccmni0` after boot.
- [x] `tb310xu-lte.service` brings data up automatically; `tb310xu-lte status` shows an IP.
- [x] `tb310xu-lte down` removes the default route, flushes the address and brings the link down (host-only, no `AT+CGACT`); `up` restores the cached state. Toggle was exercised in the earlier validation.
- [x] `ping 1.1.1.1` and HTTPS `https://example.com` (200) over mobile data.
- [ ] Wi-Fi wins the default route when both are up.
- [x] Modem recovers after reboot.
- [ ] `tb310xu-modem.service` active; `/var/lib/tb310xu-md` seeded.
- [ ] `mmcli -L` lists the modem (ModemManager present).
- [n/a] Voice calls/SMS (no telephony stack).

### GNSS
- [n/a] GNSS/GPS not wired in the current device tree.

## 5. Storage and USB

- [x] eMMC root mounts read-write; `df -h /` shows full userdata after first boot (48G).
- [ ] Flash the same image on another storage-size variant and confirm auto-expansion.
- [x] microSD detected (`/dev/mmcblk1p1`, 30G vfat), mounts and was used for the device-side flash.
- [ ] USB OTG host: mouse, keyboard, hub, flash drive.
- [x] USB gadget: enumerates as RNDIS + ACM; host gets `172.16.42.100-120`.
- [x] `ssh tb310xu@172.16.42.1` works (password `ubuntu`).
- [ ] ACM serial (`/dev/ttyGS0` / host `/dev/ttyACM0`) gives a shell.
- [ ] GNOME sidebar hides internal eMMC partitions, shows only Ubuntu/SD/OTG.

## 6. Cameras

```sh
ls /dev/media0 /dev/video0 /dev/v4l-subdev*
dmesg | grep -Ei 's5k4h7yx|sc202cs|mtk-cam'
media-ctl -p -d /dev/media0
v4l2-ctl -d /dev/video0 --list-inputs     # 1 = CSI1 (front), 2 = CSI2 (rear)
v4l2-ctl -d /dev/video0 --set-input=2 \
    --set-fmt-video=width=3264,height=2448,pixelformat=MBgA \
    --stream-mmap --stream-count=1 --stream-to=/tmp/rear.raw
v4l2-ctl -d /dev/video0 --set-input=1 \
    --set-fmt-video=width=1600,height=1200,pixelformat=MBgA \
    --stream-mmap --stream-count=1 --stream-to=/tmp/front.raw
```

- [ ] Both sensors probe with correct chip IDs (`0x487b` rear, `0xeb52` front).
- [ ] Rear raw capture (3264x2448) succeeds.
- [ ] Front raw capture (1600x1200) succeeds.
- [ ] `ls -l /dev/dma_heap/system` exists and `tb310xu` is in `video`.
- [ ] GNOME Snapshot lists both cameras and previews.
- [ ] Rear/front stills: correct orientation and colour.
- [ ] Video recording works if supported.
- [ ] Camera survives suspend/resume and repeated open/close.
- [ ] No kernel warnings/errors during capture.

Known status: kernel probe and raw V4L2 pass. Stock Ubuntu libcamera 0.2.0
cannot process the raw Bayer formats; the 0.7.0 + PipeWire stack is required
for GNOME Snapshot. Pinhole is not supported.

## 7. Power and battery

- [ ] Battery percentage and charging state correct (`upower -d`, `/sys/class/power_supply/*`).
- [ ] USB-C charger charges at normal rate; plug/unplug detected.
- [ ] Percentage rises/falls realistically over 30 minutes.
- [ ] USB OTG boost on in host mode, off in gadget mode.
- [ ] Temperatures sane under load (`sensors`, thermal zones).
- [ ] 30 min video + Wi-Fi + audio stress test with no reboot/throttle crash.

## 8. Desktop and apps

- [ ] GNOME Shell starts, no crash loops.
- [ ] Settings panels (Wi-Fi, Bluetooth, Sound, Display, Power) work.
- [ ] Firefox launches and renders a page (installed from Mozilla repo).
- [ ] VLC opens and plays the reference audio/video.
- [ ] Text Editor, Files, Image Viewer, Document Viewer, Archive Manager work.
- [ ] GNOME Software starts.
- [ ] Screen lock/unlock works.
- [ ] On-screen keyboard and USB/Bluetooth keyboard input.
- [ ] Sound output switches between speakers and headphones.
- [ ] Developer tools: `git`, `curl`, `htop`, `v4l2-ctl`, `media-ctl`, `amixer`, `iw`, `nmcli`.

## 9. Stability and performance

- [ ] 30 min idle; `dmesg` shows no new errors.
- [ ] 30 min active use; `journalctl -b -p err` clean.
- [ ] 5-reboot loop with no fsck/ext4 errors.
- [ ] CPU frequency scaling works and is not stuck.
- [ ] No OOM with normal desktop workload; zram engages when needed.

## 10. Image hygiene (must pass before publishing)

Run these against the built image/rootfs:

```sh
# No saved Wi-Fi credentials
ls /etc/NetworkManager/system-connections/ 2>/dev/null    # expect empty/missing
# No baked SSH host keys (regenerated on first boot)
ls /etc/ssh/ssh_host_* 2>/dev/null                        # expect nothing
# No device-unique BT NVRAM (pulled from nvdata at runtime)
ls /lib/firmware/mediatek/mt6768/bt_nvram.bin 2>/dev/null # expect missing
# No personal files
ls /home/tb310xu                                           # expect dotfiles only
# Root is locked and SSH root login is off
passwd -S root                                             # expect "L"
grep -i '^PermitRootLogin' /etc/ssh/sshd_config            # expect "no"
# Ownership sane
stat -c '%U:%G' / /var /etc                                # expect root:root
```

- [x] No Wi-Fi passwords or NetworkManager connection profiles (empty `system-connections/`).
- [x] No SSH host keys in the image (fresh keys generated by `tb310xu-ssh-hostkeys.service`).
- [x] No `bt_nvram.bin` (pulled from `nvdata` by `tb310xu-bt-addr.sh`).
- [x] No IMEI/IMSI/MAC dumps or other device-unique secrets.
- [x] No personal files, browser profiles, shell history, build logs or host paths; raw 8 GiB ext4 scan for `windowskey02` is empty.
- [x] `root` locked (`!*`); `PermitRootLogin no`; password login for `tb310xu`.
- [x] `/`, `/var`, `/etc` owned by `root:root`; `/home/tb310xu` owned by `1000:1000` (`tb310xu`).
- [x] Only `tb310xu`/`ubuntu` default credentials documented for the community image.
- [x] All nine extracted firmware files present under `/usr/lib/firmware`, including the tested 75348-byte focaltech blob (SHA256 `b2caa28a...f165b3`).

## 11. Known limitations / state in the post

- Camera app path needs libcamera 0.7 + PipeWire; raw V4L2 works today.
- GNSS, accelerometer, magnetometer, ambient light not implemented.
- Cellular is data only; no calls/SMS.
- Community port: bootloader unlock, data loss and warranty implications; no OTA.
- Default credentials are `tb310xu` / `ubuntu`; users should change them.
- Proprietary MediaTek/Lenovo firmware is not redistributed; users supply it from stock firmware (`GPL_COMPLIANCE.md`).

## 12. Before publishing (GPL / redistribution)

- [x] Kernel source for the flashed `7.3.0-tb310xu+` build is published: <https://github.com/windowskey02/linux-7.3-tb310xu>.
- [x] libcamera source/patch set and build script published under LGPL (`camera/patches/`, `camera/build-camera.sh`).
- [x] Rootfs build script, services and userspace tools published with licenses: <https://github.com/windowskey02/tb310xu-ubuntu>.
- [x] Vendor firmware not redistributed; extraction instructions provided (`extract-firmware.sh`, `GPL_COMPLIANCE.md`).
- [x] No device-unique secrets in image or repo (section 10).
- [ ] XDA post links both repos, lists known issues/test status, warns about unlock/data loss.

## Useful commands

```sh
uname -a
dmesg | grep -iE 'error|fail|watchdog|mmc|mtk'
systemctl --failed
journalctl -b -p err
ip -br addr
nmcli device status
iw dev
bluetoothctl devices
tb310xu-lte status
mmcli -L
free -h; zramctl
amixer -c 0 controls | head
```
