#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KVER_LABEL="${KVER_LABEL:-7.5}"
KBASE_COMMIT="${KBASE_COMMIT:-19ccdec18fd37b0d8444f1eccf231f2e344450a2}"
NVVER="${NVVER:-620.85.02}"
KSRC="${KSRC:-$ROOT/build/linux-7.5}"
NVSRC="${NVSRC:-$ROOT/build/nv-7.5/NVIDIA-kernel-module-source-${NVVER}}"
OUT="${OUT:-$ROOT/out}"
JOBS="${JOBS:-$(nproc)}"
KDEB_PKGVERSION="${KDEB_PKGVERSION:-7.5~pre1-n1x-15}"
BUILD_DBG="${BUILD_DBG:-0}"
MAINTAINER="${MAINTAINER:-Peter Favrholdt <linux@how.dk>}"

mkdir -p "$OUT"

if [[ ! -d "$KSRC" ]]; then
  echo "==> [0a/4] Preparing Linux ${KVER_LABEL} tree at $KSRC (base ${KBASE_COMMIT:0:12})..."
  mkdir -p "$(dirname "$KSRC")"
  git clone https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git "$KSRC"
  cd "$KSRC"
  git checkout -b n1x-7.5-port "$KBASE_COMMIT"
  if [[ -f "$ROOT/patches/linux-7.5/n1x-linux-7.5-bundle.patch.xz" ]]; then
    xz -dc "$ROOT/patches/linux-7.5/n1x-linux-7.5-bundle.patch.xz" | git am --3way
  fi
  cp "$ROOT/config/config.n1x-arm64-7.5" "$KSRC/.config"
  echo "-7.5pre-n1x-debian" > "$KSRC/localversion"
  git add -f localversion
  git commit -m "build: set localversion -7.5pre-n1x-debian"
  git tag -f -a 7.5pre-n1x-debian -m "Debian N1X Linux 7.5pre"
fi

if [[ ! -d "$NVSRC" ]]; then
  echo "==> [0b/4] Extracting and patching NVIDIA ${NVVER} open kernel module source..."
  NVTAR="$ROOT/src/NVIDIA-kernel-module-source-${NVVER}.tar.xz"
  if [[ ! -f "$NVTAR" ]]; then
    echo "ERROR: $NVTAR not found. Place NVIDIA-kernel-module-source-${NVVER}.tar.xz in $ROOT/src/." >&2
    exit 1
  fi
  mkdir -p "$(dirname "$NVSRC")"
  tar -xf "$NVTAR" -C "$(dirname "$NVSRC")"
  cd "$NVSRC"
  for nvp in "$ROOT/patches/nvidia-${NVVER}"/nvidia-*.patch; do
    [[ -f "$nvp" ]] || continue
    echo "    -> $(basename "$nvp")"
    patch --batch -Np1 --fuzz=0 --silent < "$nvp"
  done
fi

echo "==> [1/4] Finalizing Linux ${KVER_LABEL} config (olddefconfig)..."
cd "$KSRC"
make olddefconfig
KREL="$(make -s kernelrelease)"
echo "    Building kernel release: $KREL (package version: $KDEB_PKGVERSION)"

echo "==> [2/4] Building Debian kernel packages (bindeb-pkg) with nice -n 10 -j$JOBS..."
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

PARENT_DIR="$(dirname "$KSRC")"
rm -f "$OUT/linux-image-${KREL}_${KDEB_PKGVERSION}_arm64.deb" \
      "$OUT/linux-headers-${KREL}_${KDEB_PKGVERSION}_arm64.deb" \
      "$OUT/linux-libc-dev_${KDEB_PKGVERSION}_arm64.deb"
mv -v "$PARENT_DIR"/linux-*_"${KDEB_PKGVERSION}"_*.deb \
      "$PARENT_DIR"/linux-upstream_"${KDEB_PKGVERSION}"_*.buildinfo \
      "$PARENT_DIR"/linux-upstream_"${KDEB_PKGVERSION}"_*.changes \
      "$OUT/" 2>/dev/null || true

echo "==> [3/4] Building matching NVIDIA ${NVVER} open kernel modules for $KREL..."
cd "$NVSRC"
rm -rf kernel-open/conftest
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
  https://github.com/pfavr/debian-n1x
  Linux base commit: ${KBASE_COMMIT} (GPL-2.0-only; see /usr/share/common-licenses/GPL-2)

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
Description: Linux ${KVER_LABEL} (pre-rc1) kernel for NVIDIA N1X / Lenovo Yoga Pro 9 15N1X11 (${KREL})
 Clean N1X-only arm64 Linux ${KVER_LABEL} merge-window kernel built for NVIDIA N1X
 (GB10/GB20B) laptops including the Lenovo Yoga Pro 9 15N1X11 (83SR/83SS),
 using mainline ideapad-laptop (IDEA4003) + Lenovo WMI and paired with matching
 GPL/MIT NVIDIA ${NVVER} open kernel modules.
EOF

find "$STAGE" -type d -exec chmod 0755 {} +
(cd "$STAGE" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE/DEBIAN/md5sums"

dpkg-deb --root-owner-group -Zxz -b "$STAGE" "$IMG_DEB"
ls -lh "$OUT"/linux-*_"${KDEB_PKGVERSION}"_*.deb
