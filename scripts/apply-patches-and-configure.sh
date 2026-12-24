#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KVER="${KVER:-7.3.6}"
NVVER="${NVVER:-620.85.02}"
KSRC="$ROOT/build/linux-${KVER}"
NVSRC="$ROOT/build/NVIDIA-kernel-module-source-${NVVER}"

FRESH=0
if [[ "${1:-}" == "--fresh" ]]; then
  FRESH=1
fi

if [[ $FRESH -eq 1 || ! -d "$KSRC" || ! -d "$NVSRC" ]]; then
  echo "==> [0/4] Extracting clean Linux ${KVER} and NVIDIA ${NVVER} source tarballs..."
  mkdir -p "$ROOT/build"
  rm -rf "$KSRC" "$NVSRC"
  tar -xf "$ROOT/src/linux-${KVER}.tar.xz" -C "$ROOT/build"
  tar -xf "$ROOT/src/NVIDIA-kernel-module-source-${NVVER}.tar.xz" -C "$ROOT/build"
fi

echo "==> [1/4] Applying 4-tier N1X kernel patch stack onto Linux ${KVER}..."
cd "$KSRC"
count=0
for tier in \
  01-n1x-soc-base \
  02-upstream-submitted \
  03-upstream-staged \
  04-local-workarounds; do
  echo "  [${tier}]"
  for kp in "$ROOT/patches/${tier}"/*.patch; do
    [[ -f "$kp" ]] || continue
    echo "    -> $(basename "$kp")"
    patch --batch -Np1 --fuzz=0 --silent < "$kp"
    count=$((count + 1))
  done
done
echo "    Applied ${count} clean N1X kernel patches (--fuzz=0)."

echo "==> [2/4] Configuring Debian N1X kernel (.config)..."
cp "$ROOT/config/config.n1x-arm64" "$KSRC/.config"
"$KSRC/scripts/config" --file "$KSRC/.config" \
  --set-str CONFIG_LOCALVERSION "-n1x-debian" \
  --module CONFIG_LENOVO_ARM64_VPC \
  --module CONFIG_SENSORS_NVIDIA_SPBM \
  --set-str CONFIG_SYSTEM_TRUSTED_KEYS "" \
  --set-str CONFIG_SYSTEM_REVOCATION_KEYS "" \
  --disable CONFIG_MODULE_SIG_ALL \
  --disable CONFIG_DEBUG_INFO_BTF

echo "==> [3/4] Applying NVIDIA ${NVVER} open-gpu-kernel-modules N1X & GB20B patches..."
cd "$NVSRC"
for nvp in "$ROOT/patches/nvidia-${NVVER}"/nvidia-*.patch; do
  [[ -f "$nvp" ]] || continue
  echo "    -> $(basename "$nvp")"
  patch --batch -Np1 --fuzz=0 --silent < "$nvp"
done

echo "==> [4/4] Preparation complete!"
