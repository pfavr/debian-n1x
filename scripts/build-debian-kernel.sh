#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KVER="${KVER:-7.3.6}"
NVVER="${NVVER:-620.85.02}"
KSRC="$ROOT/build/linux-${KVER}"
NVSRC="$ROOT/build/NVIDIA-kernel-module-source-${NVVER}"
OUT="${OUT:-$ROOT/out}"
JOBS="${JOBS:-$(nproc)}"
KDEB_PKGVERSION="${KDEB_PKGVERSION:-${KVER}-n1x-9}"
BUILD_DBG="${BUILD_DBG:-0}"
MAINTAINER="${MAINTAINER:-Peter Favrholdt <linux@how.dk>}"

mkdir -p "$OUT"

echo "==> [1/4] Finalizing kernel config (olddefconfig)..."
cd "$KSRC"
make olddefconfig
KREL="$(make -s kernelrelease)"
echo "    Building kernel release: $KREL (package version: $KDEB_PKGVERSION)"

echo "==> [2/4] Building Debian kernel packages (bindeb-pkg) with -j$JOBS..."
PROFILE_ENV=()
if [[ "$BUILD_DBG" != "1" ]]; then
  PROFILE_ENV=(DEB_BUILD_PROFILES="pkg.linux-upstream.nokerneldbg")
fi

nice -n 10 env \
  DEBFULLNAME="Peter Favrholdt" \
  DEBEMAIL="linux@how.dk" \
  KDEB_PKGVERSION="$KDEB_PKGVERSION" \
  "${PROFILE_ENV[@]}" \
  make -j"$JOBS" bindeb-pkg

rm -f "$OUT/linux-image-${KREL}_${KDEB_PKGVERSION}_arm64.deb" \
      "$OUT/linux-headers-${KREL}_${KDEB_PKGVERSION}_arm64.deb" \
      "$OUT/linux-libc-dev_${KDEB_PKGVERSION}_arm64.deb"
mv -v "$ROOT/build"/linux-*_"${KDEB_PKGVERSION}"_*.deb \
      "$ROOT/build"/linux-upstream_"${KDEB_PKGVERSION}"_*.buildinfo \
      "$ROOT/build"/linux-upstream_"${KDEB_PKGVERSION}"_*.changes \
      "$OUT/" 2>/dev/null || true

echo "==> [3/4] Building matching NVIDIA ${NVVER} open kernel modules for $KREL..."
cd "$NVSRC"
nice -n 10 make -j"$JOBS" \
  SYSSRC="$KSRC" \
  SYSOUT="$KSRC" \
  IGNORE_PREEMPT_RT_PRESENCE=1 \
  modules

mkdir -p "$OUT/nvidia-modules-$KREL"
cp -v kernel-open/*.ko "$OUT/nvidia-modules-$KREL/"

echo "==> [4/4] Packaging NVIDIA ${NVVER} open modules and Debian dependencies into linux-image-${KREL}..."
IMG_DEB="$OUT/linux-image-${KREL}_${KDEB_PKGVERSION}_arm64.deb"
if [[ ! -f "$IMG_DEB" ]]; then
  echo "ERROR: Expected $IMG_DEB not found!" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

dpkg-deb -R "$IMG_DEB" "$STAGE"

EXTRADIR="$STAGE/lib/modules/$KREL/extramodules"
mkdir -p "$EXTRADIR"
for ko in "$OUT/nvidia-modules-$KREL"/*.ko; do
  zstd -f -q -19 -T0 "$ko" -o "$EXTRADIR/$(basename "$ko").zst"
done

/sbin/depmod -b "$STAGE" -F "$KSRC/System.map" "$KREL"

DOCDIR="$STAGE/usr/share/doc/linux-image-${KREL}"
mkdir -p "$DOCDIR"
cat >> "$DOCDIR/copyright" <<EOF

------------------------------------------------------------------------------
N1X Kernel Patch Series & Bundled NVIDIA Open GPU Kernel Modules (${NVVER})
------------------------------------------------------------------------------
N1X patch stack and packaging scripts:
  https://github.com/pfavr/debian-n1x (GPL-2.0-only; see /usr/share/common-licenses/GPL-2)

Bundled extramodules (lib/modules/${KREL}/extramodules/nvidia*.ko.zst):
  Built from NVIDIA/open-gpu-kernel-modules ${NVVER}
  (https://github.com/NVIDIA/open-gpu-kernel-modules, tag ${NVVER})
  with patches from https://github.com/pfavr/debian-n1x/tree/main/patches/nvidia-${NVVER}
  Dual-licensed under MIT OR GPL-2.0:

EOF
if [[ -f "$NVSRC/COPYING" ]]; then
  cat "$NVSRC/COPYING" >> "$DOCDIR/copyright"
fi
chmod 0644 "$DOCDIR/copyright"

cat > "$STAGE/DEBIAN/preinst" <<EOF
#!/bin/sh
set -e

if [ "\$1" = "upgrade" ] && [ "\$(stat -f -c %T /boot 2>/dev/null || true)" = "msdos" ]; then
    rm -f "/boot/vmlinuz-${KREL}" "/boot/System.map-${KREL}" "/boot/config-${KREL}"
fi

export DEB_MAINT_PARAMS="\$*"
export INITRD=Yes
hookdirs=
for dir in /etc/kernel /usr/share/kernel; do
    test -d "\$dir/preinst.d" || continue
    hookdirs="\$hookdirs \$dir/preinst.d"
done
hookdirs="\${hookdirs# }"
test -n "\$hookdirs" && run-parts --arg="${KREL}" --arg="/boot/vmlinuz-${KREL}" \$hookdirs
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/preinst"

cat > "$STAGE/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e

if [ "\$1" = "configure" ]; then
    depmod -a ${KREL}
fi

export DEB_MAINT_PARAMS="\$*"
export INITRD=Yes
hookdirs=
for dir in /etc/kernel /usr/share/kernel; do
    test -d "\$dir/postinst.d" || continue
    hookdirs="\$hookdirs \$dir/postinst.d"
done
hookdirs="\${hookdirs# }"
test -n "\$hookdirs" && run-parts --arg="${KREL}" --arg="/boot/vmlinuz-${KREL}" \$hookdirs
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/postinst"

INSTALLED_SIZE="$(du -sk --exclude=DEBIAN "$STAGE" | awk '{print $1}')"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: linux-image-${KREL}
Source: linux-upstream
Version: ${KDEB_PKGVERSION}
Architecture: arm64
Maintainer: ${MAINTAINER}
Installed-Size: ${INSTALLED_SIZE}
Provides: linux-image
Depends: kmod, initramfs-tools | linux-initramfs-tool, firmware-mediatek, firmware-cirrus, wireless-regdb, nvidia-firmware-n1x-${NVVER}
Recommends: n1x-laptop-support
Suggests: linux-headers-${KREL}, n1x-camera-dkms, firmware-misc-nonfree
Section: kernel
Priority: optional
Homepage: https://github.com/pfavr/debian-n1x
Description: Linux ${KVER} kernel for NVIDIA N1X / Lenovo Yoga Pro 9 15N1X11 (${KREL})
 Clean N1X-only arm64 Linux ${KVER} kernel built for NVIDIA N1X (GB10/GB20B)
 laptops including the Lenovo Yoga Pro 9 15N1X11 (83SR/83SS), paired with
 matching GPL/MIT NVIDIA ${NVVER} open kernel modules.
EOF

find "$STAGE" -type d -exec chmod 0755 {} +
(cd "$STAGE" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE/DEBIAN/md5sums"

dpkg-deb --root-owner-group -Zxz -b "$STAGE" "$IMG_DEB"
ls -lh "$OUT"/linux-*_"${KDEB_PKGVERSION}"_*.deb
