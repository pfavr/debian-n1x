#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$ROOT/out}"
SUP_PKGVER="${SUP_PKGVER:-1.1.0-9}"
KREL="${KREL:-7.4.0-7.5pre-n1x-debian}"
META_PKGVER="${META_PKGVER:-7.5~pre1-n1x-15}"
MAINTAINER="${MAINTAINER:-Peter Favrholdt <linux@how.dk>}"

mkdir -p "$OUT"
STAGE_SUP="$(mktemp -d)"
STAGE_MIMG="$(mktemp -d)"
STAGE_MHDR="$(mktemp -d)"
trap 'rm -rf "$STAGE_SUP" "$STAGE_MIMG" "$STAGE_MHDR"' EXIT

# ----------------------------------------------------------------------------
# 1. Build n1x-laptop-support_<ver>_arm64.deb
# ----------------------------------------------------------------------------
echo "==> [1/2] Building n1x-laptop-support_${SUP_PKGVER}_arm64.deb..."
SUP_SRC="$ROOT/packaging/n1x-laptop-support"

mkdir -p "$STAGE_SUP/DEBIAN" "$STAGE_SUP/usr/share/doc/n1x-laptop-support"
cp -a "$SUP_SRC"/* "$STAGE_SUP/"
cat > "$STAGE_SUP/usr/share/doc/n1x-laptop-support/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: n1x-laptop-support
Source: https://github.com/pfavr/debian-n1x

Files: *
Copyright: 2026 Peter Favrholdt <linux@how.dk>
License: GPL-2.0-only
 Distributed under the terms of the GNU General Public License version 2.
 On Debian systems, see /usr/share/common-licenses/GPL-2.

Files: usr/lib/n1x-laptop-support/libn1x-kde-conservation.so
Copyright: 2026 Peter Favrholdt <linux@how.dk>
License: MIT
 Licensed under the Expat/MIT license (SPDX-License-Identifier: MIT); see
 packaging/n1x-kde-conservation/n1x_kde_conservation.c in the source repository.

Files: usr/share/alsa/ucm2/*
Copyright: 2026 NVIDIA CORPORATION & AFFILIATES
           2026 Peter Favrholdt <linux@how.dk>
License: BSD-3-Clause
 Licensed under BSD-3-Clause (SPDX-License-Identifier: BSD-3-Clause); each
 installed UCM2 configuration file carries its full copyright and SPDX header.
EOF
chmod 0644 "$STAGE_SUP/usr/share/doc/n1x-laptop-support/copyright"
mkdir -p "$STAGE_SUP/usr/lib/n1x-laptop-support"
nice -n 10 gcc -O2 -Wall -Wextra -fPIC -shared \
    "$ROOT/packaging/n1x-kde-conservation/n1x_kde_conservation.c" \
    -o "$STAGE_SUP/usr/lib/n1x-laptop-support/libn1x-kde-conservation.so" \
    -ldl
find "$STAGE_SUP" -type d -exec chmod 0755 {} +

chmod 0755 "$STAGE_SUP/usr/bin/n1x-spbm-power" \
           "$STAGE_SUP/usr/sbin/n1x-extract-speaker-firmware" \
           "$STAGE_SUP/usr/lib/n1x-laptop-support/kde-chargethresholdhelper" \
           "$STAGE_SUP/usr/lib/n1x-laptop-support/n1x-display-refresh" \
           "$STAGE_SUP/usr/lib/systemd/system-sleep/00-n1x-qt6-gl-reset" \
           "$STAGE_SUP/usr/share/initramfs-tools/hooks/n1x-hardware" \
           "$STAGE_SUP/usr/share/initramfs-tools/scripts/init-top/n1x-boot-brightness"
chmod 0644 "$STAGE_SUP/etc/default/n1x-spbm-power" \
           "$STAGE_SUP/etc/default/n1x-display-refresh" \
           "$STAGE_SUP/etc/modprobe.d/"*.conf \
           "$STAGE_SUP/etc/modules-load.d/"*.conf \
           "$STAGE_SUP/usr/lib/n1x-laptop-support/libn1x-kde-conservation.so" \
           "$STAGE_SUP/usr/lib/udev/rules.d/"*.rules \
           "$STAGE_SUP/usr/lib/systemd/system/"*.service \
           "$STAGE_SUP/usr/lib/systemd/user/"*.service \
           "$STAGE_SUP/usr/share/dbus-1/system-services/"*.service \
           "$STAGE_SUP/usr/share/alsa/ucm2/MediaTek/mt8901-soundwir/"*.conf \
           "$STAGE_SUP/usr/share/wireplumber/wireplumber.conf.d/"*.conf

cat > "$STAGE_SUP/DEBIAN/conffiles" <<'EOF'
/etc/default/n1x-display-refresh
/etc/default/n1x-spbm-power
/etc/modprobe.d/nvidia-n1x.conf
/etc/modprobe.d/spbm.conf
/etc/modules-load.d/n1x-audio-led.conf
/etc/modules-load.d/spbm.conf
EOF

cat > "$STAGE_SUP/DEBIAN/preinst" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "install" ] || [ "$1" = "upgrade" ]; then
    dpkg-divert --package n1x-laptop-support --add --rename \
        --divert /usr/share/dbus-1/system-services/org.kde.powerdevil.chargethresholdhelper.service.distrib \
        /usr/share/dbus-1/system-services/org.kde.powerdevil.chargethresholdhelper.service
fi
exit 0
EOF
chmod 0755 "$STAGE_SUP/DEBIAN/preinst"

cat > "$STAGE_SUP/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "configure" ]; then
    if [ -d /run/systemd/system ]; then
        systemctl daemon-reload || true
        if [ -z "$2" ]; then
            systemctl enable n1x-spbm-power.service || true
            systemctl enable n1x-boot-brightness.service || true
        fi
    fi
    if command -v udevadm >/dev/null 2>&1 && [ -d /run/udev ]; then
        udevadm control --reload-rules || true
        udevadm trigger --action=change --subsystem-match=sound || true
    fi
    if [ ! -f /usr/lib/firmware/cirrus/cs35l56-b0-dsp1-misc-17aa3805-amp1.bin ] && \
       [ ! -f /lib/firmware/cirrus/cs35l56-b0-dsp1-misc-17aa3805-amp1.bin ]; then
        echo "NOTE: Lenovo Yoga Pro 9 CS35L56 speaker DSP tunings not extracted yet."
        echo "      Run 'sudo n1x-extract-speaker-firmware --auto' to extract left/right speaker EQ from Windows."
    fi
fi
exit 0
EOF
chmod 0755 "$STAGE_SUP/DEBIAN/postinst"

cat > "$STAGE_SUP/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "remove" ] && [ -d /run/systemd/system ]; then
    systemctl disable --now n1x-spbm-power.service 2>/dev/null || true
    systemctl disable n1x-boot-brightness.service 2>/dev/null || true
    systemctl disable lenovo-conservation-mode.service 2>/dev/null || true
fi
exit 0
EOF
chmod 0755 "$STAGE_SUP/DEBIAN/prerm"

cat > "$STAGE_SUP/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e

if [ "$1" = "remove" ] || [ "$1" = "abort-install" ] || [ "$1" = "disappear" ]; then
    dpkg-divert --package n1x-laptop-support --remove --rename \
        --divert /usr/share/dbus-1/system-services/org.kde.powerdevil.chargethresholdhelper.service.distrib \
        /usr/share/dbus-1/system-services/org.kde.powerdevil.chargethresholdhelper.service
fi
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
fi
if command -v udevadm >/dev/null 2>&1 && [ -d /run/udev ]; then
    udevadm control --reload-rules || true
fi
exit 0
EOF
chmod 0755 "$STAGE_SUP/DEBIAN/postrm"

SUP_SIZE="$(du -sk --exclude=DEBIAN "$STAGE_SUP" | awk '{print $1}')"
cat > "$STAGE_SUP/DEBIAN/control" <<EOF
Package: n1x-laptop-support
Version: ${SUP_PKGVER}
Architecture: arm64
Maintainer: ${MAINTAINER}
Installed-Size: ${SUP_SIZE}
Depends: python3, python3-gi, systemd, udev, initramfs-tools
Recommends: alsa-ucm-conf, firmware-mediatek, firmware-cirrus, wireless-regdb, wireplumber
Homepage: https://github.com/pfavr/debian-n1x
Section: admin
Priority: optional
Description: Debian platform integration for NVIDIA N1X laptops (Lenovo Yoga Pro 9)
 Provides udev rules, modprobe/modules-load configs, initramfs hooks, audio
 topologies, speaker DSP extraction, and systemd services for NVIDIA N1X
 (GB10/GB20B) arm64 laptops running Debian:
  - CPPC frequency range & autonomous selection restore (71-n1x-cppc.rules)
  - Secure Boot-compatible SPBM PL1/PL2 power management via hwmon sysfs
    (n1x-spbm-power + systemd unit + AC/battery udev trigger)
  - Early-boot initramfs I2C-HID keyboard modules and OLED initial
    backlight helper
  - MT8901 SoundWire ALSA UCM2 topologies (CS42L43 + CS35L56) with hardware
    mic-mute LED integration (snd-ctl-led + platform::micmute), WirePlumber
    device naming, and Lenovo 17aa:3805 CS35L56 stereo DSP/EQ extractor
    (n1x-extract-speaker-firmware)
  - Optional Lenovo Arm64 VPC 80% battery conservation service (IDEA4003)
    and KDE PowerDevil IDEA4003 conservation_mode integration
  - Event-driven KDE Wayland 60 Hz / 165 Hz OLED refresh-rate switching tied
    to UPower battery/AC state and PowerProfiles (n1x-display-refresh)
  - Pre-chvt1 Qt 6 Wayland EGL recovery hook across cold GSP hibernate resume
    (00-n1x-qt6-gl-reset)
EOF

(cd "$STAGE_SUP" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE_SUP/DEBIAN/md5sums"
SUP_DEB="$OUT/n1x-laptop-support_${SUP_PKGVER}_arm64.deb"
dpkg-deb --root-owner-group -Zxz -b "$STAGE_SUP" "$SUP_DEB"

# ----------------------------------------------------------------------------
# 2. Build linux-image-n1x-debian & linux-headers-n1x-debian meta-packages
# ----------------------------------------------------------------------------
echo "==> [2/2] Building linux-image-n1x-debian & linux-headers-n1x-debian meta-packages (${META_PKGVER})..."
mkdir -p "$STAGE_MIMG/DEBIAN" "$STAGE_MIMG/usr/share/doc/linux-image-n1x-debian"
cat > "$STAGE_MIMG/usr/share/doc/linux-image-n1x-debian/README" <<EOF
Meta-package tracking the latest stable NVIDIA N1X Debian Sid kernel (${KREL}).
EOF
cat > "$STAGE_MIMG/usr/share/doc/linux-image-n1x-debian/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: linux-image-n1x-debian
Source: https://github.com/pfavr/debian-n1x

Files: *
Copyright: 2026 Peter Favrholdt <linux@how.dk>
License: GPL-2.0-only
 On Debian systems, see /usr/share/common-licenses/GPL-2.
EOF
cat > "$STAGE_MIMG/DEBIAN/control" <<EOF
Package: linux-image-n1x-debian
Version: ${META_PKGVER}
Architecture: arm64
Maintainer: ${MAINTAINER}
Installed-Size: 8
Depends: linux-image-${KREL} (>= ${META_PKGVER})
Recommends: n1x-laptop-support
Homepage: https://github.com/pfavr/debian-n1x
Section: kernel
Priority: optional
Description: Linux kernel for NVIDIA N1X laptops on Debian Sid (meta-package)
 This package always depends on the latest stable NVIDIA N1X arm64 Linux
 kernel image (${KREL}) for seamless upgrades via 'apt upgrade'.
EOF
(cd "$STAGE_MIMG" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE_MIMG/DEBIAN/md5sums"
MIMG_DEB="$OUT/linux-image-n1x-debian_${META_PKGVER}_arm64.deb"
dpkg-deb --root-owner-group -Zxz -b "$STAGE_MIMG" "$MIMG_DEB"

mkdir -p "$STAGE_MHDR/DEBIAN" "$STAGE_MHDR/usr/share/doc/linux-headers-n1x-debian"
cat > "$STAGE_MHDR/usr/share/doc/linux-headers-n1x-debian/README" <<EOF
Meta-package tracking the latest stable NVIDIA N1X Debian Sid kernel headers (${KREL}).
EOF
cat > "$STAGE_MHDR/usr/share/doc/linux-headers-n1x-debian/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: linux-headers-n1x-debian
Source: https://github.com/pfavr/debian-n1x

Files: *
Copyright: 2026 Peter Favrholdt <linux@how.dk>
License: GPL-2.0-only
 On Debian systems, see /usr/share/common-licenses/GPL-2.
EOF
cat > "$STAGE_MHDR/DEBIAN/control" <<EOF
Package: linux-headers-n1x-debian
Version: ${META_PKGVER}
Architecture: arm64
Maintainer: ${MAINTAINER}
Installed-Size: 8
Depends: linux-headers-${KREL} (>= ${META_PKGVER})
Homepage: https://github.com/pfavr/debian-n1x
Section: kernel
Priority: optional
Description: Linux kernel headers for NVIDIA N1X laptops on Debian Sid (meta-package)
 This package always depends on the matching Linux kernel headers (${KREL})
 so DKMS modules such as n1x-camera-dkms rebuild automatically on upgrades.
EOF
(cd "$STAGE_MHDR" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE_MHDR/DEBIAN/md5sums"
MHDR_DEB="$OUT/linux-headers-n1x-debian_${META_PKGVER}_arm64.deb"
dpkg-deb --root-owner-group -Zxz -b "$STAGE_MHDR" "$MHDR_DEB"

ls -lh "$SUP_DEB" "$MIMG_DEB" "$MHDR_DEB"
