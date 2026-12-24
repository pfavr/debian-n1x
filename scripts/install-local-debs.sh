#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  exec sudo --preserve-env=KREL,KDEB_PKGVERSION,NVVER,FW_PKGVER,SUP_PKGVER,NV_PKGVER,OUT "$0" "$@"
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$ROOT/out}"
KREL="${KREL:-7.3.6-n1x-debian}"
KDEB_PKGVERSION="${KDEB_PKGVERSION:-7.3.6-n1x-5}"
NVVER="${NVVER:-620.85.02}"
FW_PKGVER="${FW_PKGVER:-${NVVER}-1}"
SUP_PKGVER="${SUP_PKGVER:-1.1.0-1}"
NV_PKGVER="${NV_PKGVER:-${NVVER}-1}"

IMG_DEB="$OUT/linux-image-${KREL}_${KDEB_PKGVERSION}_arm64.deb"
HDR_DEB="$OUT/linux-headers-${KREL}_${KDEB_PKGVERSION}_arm64.deb"
SUP_DEB="$OUT/n1x-laptop-support_${SUP_PKGVER}_arm64.deb"
FW_DEB="$OUT/nvidia-firmware-n1x-${NVVER}_${FW_PKGVER}_all.deb"
NVU_DEB="$OUT/nvidia-userspace-n1x_${NV_PKGVER}_arm64.deb"

DEBS=("$IMG_DEB" "$HDR_DEB")
[[ -f "$SUP_DEB" ]] && DEBS=("$SUP_DEB" "${DEBS[@]}")
[[ -f "$FW_DEB" ]] && DEBS=("$FW_DEB" "${DEBS[@]}")
[[ -f "$NVU_DEB" ]] && DEBS=("$NVU_DEB" "${DEBS[@]}")

for f in "${DEBS[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: Missing package $f" >&2
    exit 1
  fi
done

echo "==> [1/2] Installing local N1X Debian packages..."
apt-get update
apt-get install -y --allow-downgrades "${DEBS[@]}"

echo "==> [2/2] Syncing /boot/debian/ if using shared systemd-boot layout..."
for base in /boot /efi; do
  if [[ -d "$base/debian" ]]; then
    cp -v "/boot/vmlinuz-${KREL}" "$base/debian/vmlinuz-${KREL}"
    cp -v "/boot/initrd.img-${KREL}" "$base/debian/initrd.img-${KREL}"
  fi
done

echo "INSTALLATION COMPLETE: ${KREL} (${KDEB_PKGVERSION})"
