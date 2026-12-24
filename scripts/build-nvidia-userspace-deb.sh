#!/usr/bin/env bash
set -euo pipefail

# Build Debian Sid arm64 packages:
#   - nvidia-userspace-n1x_<ver>-1_arm64.deb
#   - nvidia-firmware-n1x-<ver>_<ver>-1_all.deb
# directly from NVIDIA's official NVIDIA-Linux-aarch64-<ver>.run installer on
# the target user's machine (so zero proprietary NVIDIA binaries need to be
# stored or redistributed in git).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NVVER="${NVVER:-620.85.02}"
PKGVER="${NV_PKGVER:-${NVVER}-1}"
MAINTAINER="${MAINTAINER:-Peter Favrholdt <linux@how.dk>}"
NVU_CFG="$ROOT/packaging/nvidia-utils"
FW_SUMS="$ROOT/packaging/nvidia-firmware-n1x/SHA256SUMS"
OUT="${OUT:-$ROOT/out}"

DOWNLOAD=0
RUNFILE=""
for arg in "$@"; do
  if [[ "$arg" == "--download" ]]; then
    DOWNLOAD=1
  else
    RUNFILE="$arg"
  fi
done
RUNFILE="${RUNFILE:-$ROOT/src/NVIDIA-Linux-aarch64-${NVVER}.run}"

mkdir -p "$OUT"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

if [[ ! -f "$RUNFILE" ]]; then
  if [[ "$DOWNLOAD" -eq 1 ]]; then
    mkdir -p "$(dirname "$RUNFILE")"
    URL="https://download.nvidia.com/XFree86/Linux-aarch64/${NVVER}/NVIDIA-Linux-aarch64-${NVVER}.run"
    echo "==> Downloading official NVIDIA ${NVVER} arm64 installer from download.nvidia.com..."
    curl -fL --retry 3 -o "$RUNFILE.part" "$URL"
    mv -f "$RUNFILE.part" "$RUNFILE"
  else
    echo "ERROR: Missing NVIDIA installer $RUNFILE" >&2
    echo "Pass '--download' or download from:" >&2
    echo "  https://download.nvidia.com/XFree86/Linux-aarch64/${NVVER}/NVIDIA-Linux-aarch64-${NVVER}.run" >&2
    exit 1
  fi
fi

EXTR="$WORKDIR/extract"
STAGE="$WORKDIR/pkg-userspace"
STAGE_FW="$WORKDIR/pkg-firmware"

echo "==> [1/4] Extracting $(basename "$RUNFILE")..."
sh "$RUNFILE" --extract-only --target "$EXTR" >/dev/null

echo "==> [2/4] Verifying and packaging nvidia-firmware-n1x-${NVVER}_${PKGVER}_all.deb..."
(cd "$EXTR/firmware" && sha256sum -c "$FW_SUMS")
mkdir -p "$STAGE_FW/DEBIAN" "$STAGE_FW/usr/lib/firmware/nvidia/${NVVER}"
install -m 0644 "$EXTR/firmware/"*.bin "$STAGE_FW/usr/lib/firmware/nvidia/${NVVER}/"
find "$STAGE_FW" -type d -exec chmod 0755 {} +

FW_SIZE="$(du -sk --exclude=DEBIAN "$STAGE_FW" | awk '{print $1}')"
cat > "$STAGE_FW/DEBIAN/control" <<EOF
Package: nvidia-firmware-n1x-${NVVER}
Version: ${PKGVER}
Architecture: all
Multi-Arch: foreign
Maintainer: ${MAINTAINER}
Installed-Size: ${FW_SIZE}
Section: non-free-firmware/kernel
Priority: optional
Description: NVIDIA ${NVVER} GSP and display firmware for N1X (GB10/GB20B)
 Proprietary NVIDIA ${NVVER} GPU System Processor (GSP), microcode, and
 T264 Display Control Engine (DCE) firmware blobs required by the matching
 NVIDIA ${NVVER} open kernel modules on NVIDIA N1X laptops.
 .
 Built locally from NVIDIA's official installer and packaged separately from
 linux-image-* so multiple N1X kernel releases can be installed side-by-side.
EOF
(cd "$STAGE_FW" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE_FW/DEBIAN/md5sums"
FW_DEB="$OUT/nvidia-firmware-n1x-${NVVER}_${PKGVER}_all.deb"
dpkg-deb --root-owner-group -Zxz -b "$STAGE_FW" "$FW_DEB"

echo "==> [3/4] Staging Debian multiarch userspace layout for ${NVVER}..."
LIBDIR="$STAGE/usr/lib/aarch64-linux-gnu"
mkdir -p \
  "$STAGE/DEBIAN" \
  "$STAGE/etc/modprobe.d" \
  "$STAGE/usr/bin" \
  "$LIBDIR/gbm" \
  "$LIBDIR/nvidia/xorg" \
  "$LIBDIR/vdpau" \
  "$STAGE/usr/lib/xorg/modules/drivers" \
  "$STAGE/usr/lib/systemd/system" \
  "$STAGE/usr/lib/systemd/system-sleep" \
  "$STAGE/usr/lib/udev/rules.d" \
  "$STAGE/usr/share/X11/xorg.conf.d" \
  "$STAGE/usr/share/dbus-1/system.d" \
  "$STAGE/usr/share/doc/nvidia" \
  "$STAGE/usr/share/glvnd/egl_vendor.d" \
  "$STAGE/usr/share/man/man1" \
  "$STAGE/usr/share/nvidia/files.d" \
  "$STAGE/usr/share/nvidia/nvidia-powerd" \
  "$STAGE/usr/share/vulkan/icd.d" \
  "$STAGE/usr/share/vulkan/implicit_layer.d"

cd "$EXTR"

install -m 0755 nvidia_drv.so "$STAGE/usr/lib/xorg/modules/drivers/nvidia_drv.so"
install -m 0755 "libglxserver_nvidia.so.${NVVER}" "$LIBDIR/nvidia/xorg/libglxserver_nvidia.so.${NVVER}"
ln -sf "libglxserver_nvidia.so.${NVVER}" "$LIBDIR/nvidia/xorg/libglxserver_nvidia.so.1"
ln -sf "libglxserver_nvidia.so.${NVVER}" "$LIBDIR/nvidia/xorg/libglxserver_nvidia.so"

LIBS=(
  "libGLX_nvidia.so.${NVVER}"
  "libEGL_nvidia.so.${NVVER}"
  "libGLESv1_CM_nvidia.so.${NVVER}"
  "libGLESv2_nvidia.so.${NVVER}"
  "libnvidia-glcore.so.${NVVER}"
  "libnvidia-eglcore.so.${NVVER}"
  "libnvidia-glsi.so.${NVVER}"
  "libnvidia-rmapi-tegra.so.${NVVER}"
  "libnvidia-api.so.1"
  "libnvidia-fbc.so.${NVVER}"
  "libnvidia-encode.so.${NVVER}"
  "libnvidia-cfg.so.${NVVER}"
  "libnvidia-ml.so.${NVVER}"
  "libnvidia-fmdrv.so.${NVVER}"
  "libnvidia-imex.so.${NVVER}"
  "libnvidia-glvkspirv.so.${NVVER}"
  "libnvidia-allocator.so.${NVVER}"
  "libnvidia-gpucomp.so.${NVVER}"
  "libnvidia-tls.so.${NVVER}"
  "libcuda.so.${NVVER}"
  "libnvcuvid.so.${NVVER}"
  "libcudadebugger.so.${NVVER}"
  "libnvidia-nvvm.so.${NVVER}"
  "libnvidia-nvvm70.so.4"
  "libnvidia-ptxjitcompiler.so.${NVVER}"
  "libnvoptix.so.${NVVER}"
  "libnvidia-rtcore.so.${NVVER}"
  "libnvidia-ngx.so.${NVVER}"
  "libnvidia-opticalflow.so.${NVVER}"
  "libnvidia-sandboxutils.so.${NVVER}"
  "libnvidia-present.so.${NVVER}"
  "libnvidia-tileiras.so.${NVVER}"
)
for lib in "${LIBS[@]}"; do
  install -m 0755 "$lib" "$LIBDIR/$lib"
done
for optlib in "libnvcuextend.so.${NVVER}" libnvidia-ngx-builtin-dlssd.so.*; do
  if [[ -f "$optlib" ]]; then
    install -m 0755 "$optlib" "$LIBDIR/$(basename "$optlib")"
  fi
done

install -m 0755 "libvdpau_nvidia.so.${NVVER}" "$LIBDIR/vdpau/libvdpau_nvidia.so.${NVVER}"
ln -sf "../libnvidia-allocator.so.${NVVER}" "$LIBDIR/gbm/nvidia-drm_gbm.so"

while IFS= read -r -d '' f; do
  soname="$(readelf -d "$f" 2>/dev/null | grep -Po 'SONAME.*: \[\K[^]]*' || true)"
  dir="$(dirname "$f")"
  bn="$(basename "$f")"
  if [[ -n "$soname" && "$soname" != "$bn" ]]; then
    ln -sf "$bn" "$dir/$soname"
    base="${soname%%.so.*}.so"
    if [[ "$base" != "$soname" && "$base" != "$bn" ]]; then
      ln -sf "$soname" "$dir/$base"
    fi
  else
    base="${bn%%.so.*}.so"
    if [[ "$base" != "$bn" ]]; then
      ln -sf "$bn" "$dir/$base"
    fi
  fi
done < <(find "$LIBDIR" -maxdepth 2 -type f -name '*.so*' -print0)

install -m 0644 10_nvidia.json "$STAGE/usr/share/glvnd/egl_vendor.d/10_nvidia.json"
install -m 0644 nvidia_icd.json "$STAGE/usr/share/vulkan/icd.d/nvidia_icd.json"
install -m 0644 nvidia_layers.json "$STAGE/usr/share/vulkan/implicit_layer.d/nvidia_layers.json"
install -m 0644 nvoptix.bin "$STAGE/usr/share/nvidia/nvoptix.bin"
install -m 0644 "nvidia-application-profiles-${NVVER}-rc" "$STAGE/usr/share/nvidia/"
install -m 0644 "nvidia-application-profiles-${NVVER}-key-documentation" "$STAGE/usr/share/nvidia/"
install -m 0644 sandboxutils-filelist.json "$STAGE/usr/share/nvidia/files.d/"
install -m 0644 dlsnetparams.csv "$STAGE/usr/share/nvidia/nvidia-powerd/"
install -m 0644 nvidia-dbus.conf "$STAGE/usr/share/dbus-1/system.d/"

for bin in nvidia-smi nvidia-debugdump nvidia-xconfig nvidia-bug-report.sh \
           nvidia-cuda-mps-server nvidia-cuda-mps-control nvidia-persistenced \
           nvidia-ngx-updater nvidia-powerd; do
  install -m 0755 "$bin" "$STAGE/usr/bin/$bin"
done
install -m 4755 nvidia-modprobe "$STAGE/usr/bin/nvidia-modprobe"

for mp in nvidia-smi.1.gz nvidia-xconfig.1.gz nvidia-cuda-mps-control.1.gz \
          nvidia-modprobe.1.gz nvidia-persistenced.1.gz; do
  [[ -f "$mp" ]] && install -m 0644 "$mp" "$STAGE/usr/share/man/man1/$mp"
done

install -m 0644 systemd/system/*.service "$STAGE/usr/lib/systemd/system/"
install -m 0755 systemd/system-sleep/nvidia "$STAGE/usr/lib/systemd/system-sleep/nvidia"
install -m 0755 systemd/nvidia-sleep.sh "$STAGE/usr/bin/nvidia-sleep.sh"

tar -xf nvidia-persistenced-init.tar.bz2
sed 's/__USER__/nvidia-persistenced/' \
  nvidia-persistenced-init/systemd/nvidia-persistenced.service.template \
  > "$STAGE/usr/lib/systemd/system/nvidia-persistenced.service"
chmod 0644 "$STAGE/usr/lib/systemd/system/nvidia-persistenced.service"

for svc in systemd-homed systemd-suspend systemd-suspend-then-hibernate \
           systemd-hibernate systemd-hybrid-sleep; do
  mkdir -p "$STAGE/usr/lib/systemd/system/${svc}.service.d"
  if [[ "$svc" == "systemd-homed" ]]; then
    install -m 0644 "$NVU_CFG/systemd-homed-override.conf" \
      "$STAGE/usr/lib/systemd/system/${svc}.service.d/10-nvidia-no-freeze-session.conf"
  else
    install -m 0644 "$NVU_CFG/systemd-suspend-override.conf" \
      "$STAGE/usr/lib/systemd/system/${svc}.service.d/10-nvidia-no-freeze-session.conf"
  fi
done

install -m 0644 "$NVU_CFG/nvidia-drm-outputclass.conf" \
  "$STAGE/usr/share/X11/xorg.conf.d/10-nvidia-drm-outputclass.conf"
install -m 0644 "$NVU_CFG/nvidia.rules" \
  "$STAGE/usr/lib/udev/rules.d/60-nvidia.rules"
install -m 0644 "$NVU_CFG/nvidia-utils.conf" \
  "$STAGE/etc/modprobe.d/nvidia-utils.conf"

install -m 0644 README.txt "$STAGE/usr/share/doc/nvidia/README"
install -m 0644 NVIDIA_Changelog "$STAGE/usr/share/doc/nvidia/NVIDIA_Changelog"
install -m 0644 LICENSE "$STAGE/usr/share/doc/nvidia/LICENSE"
cp -a html "$STAGE/usr/share/doc/nvidia/"
ln -sf nvidia "$STAGE/usr/share/doc/nvidia-utils"

find "$STAGE" -type d -exec chmod 0755 {} +

cat > "$STAGE/DEBIAN/conffiles" <<'EOF'
/etc/modprobe.d/nvidia-utils.conf
EOF

cat > "$STAGE/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
ldconfig
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
fi
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/postinst"

cat > "$STAGE/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
ldconfig
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
fi
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/postrm"

INST_SIZE="$(du -sk --exclude=DEBIAN "$STAGE" | awk '{print $1}')"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: nvidia-userspace-n1x
Version: ${PKGVER}
Architecture: arm64
Maintainer: ${MAINTAINER}
Installed-Size: ${INST_SIZE}
Depends: libc6, libglvnd0 | libegl1, libnvidia-egl-gbm1, libnvidia-egl-wayland1
Recommends: nvidia-firmware-n1x-${NVVER}
Section: non-free/libs
Priority: optional
Homepage: https://www.nvidia.com/
Description: NVIDIA ${NVVER} userspace libraries and tools for N1X (arm64)
 Packaged locally for Debian Sid arm64 from NVIDIA-Linux-aarch64-${NVVER}.run
 to match nvidia-open ${NVVER} kernel modules on NVIDIA N1X (GB10/GB20B) laptops.
EOF

(cd "$STAGE" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) > "$STAGE/DEBIAN/md5sums"

DEB="$OUT/nvidia-userspace-n1x_${PKGVER}_arm64.deb"
echo "==> [4/4] Packing $DEB..."
dpkg-deb --root-owner-group -Zxz -b "$STAGE" "$DEB"
ls -lh "$FW_DEB" "$DEB"
