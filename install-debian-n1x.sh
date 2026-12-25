#!/usr/bin/env bash
set -euo pipefail

# Turnkey 1-command Debian Sid (arm64) post-install bootstrap for NVIDIA N1X
# laptops (Lenovo Yoga Pro 9 15N1X11 / 83SR).
#
# Usage (from cloned repo or curl):
#   sudo ./install-debian-n1x.sh
#   curl -fsSL https://raw.githubusercontent.com/pfavr/debian-n1x/main/install-debian-n1x.sh | sudo bash

if [[ $EUID -ne 0 ]]; then
  echo "ERROR: Please run with sudo (e.g. 'sudo ./install-debian-n1x.sh')." >&2
  exit 1
fi

ARCH="$(dpkg --print-architecture)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "ERROR: This installer targets Debian arm64 (detected: $ARCH)." >&2
  exit 1
fi

NVVER="${NVVER:-620.85.02}"
REPO_URL="https://github.com/pfavr/debian-n1x.git"
APT_URI="https://github.com/pfavr/debian-n1x/releases/download/apt-sid"
N1X_CMDLINE="console=tty0 acpi=nospcr initcall_blacklist=simpledrm_platform_driver_init pci=hpbussize=0x20"

CLEANUP_DIR=""
trap '[[ -n "$CLEANUP_DIR" ]] && rm -rf "$CLEANUP_DIR"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
if [[ -f "$SCRIPT_DIR/keyring/debian-n1x-archive-keyring.gpg" && -x "$SCRIPT_DIR/scripts/build-nvidia-userspace-deb.sh" ]]; then
  ROOT="$SCRIPT_DIR"
else
  echo "==> Fetching pfavr/debian-n1x helper scripts..."
  apt-get update
  apt-get install -y git ca-certificates curl
  CLEANUP_DIR="$(mktemp -d)"
  git clone --depth=1 "$REPO_URL" "$CLEANUP_DIR/debian-n1x"
  ROOT="$CLEANUP_DIR/debian-n1x"
fi

echo "==> [1/6] Ensuring Debian 'contrib non-free non-free-firmware' components are enabled..."
if [[ -f /etc/apt/sources.list.d/debian.sources ]]; then
  if ! grep -q "non-free-firmware" /etc/apt/sources.list.d/debian.sources; then
    sed -i -E 's/^(Components:.*)$/\1 contrib non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources
  fi
elif [[ -f /etc/apt/sources.list ]]; then
  if ! grep -q "non-free-firmware" /etc/apt/sources.list; then
    sed -i -E '/^deb .*debian/ { /non-free-firmware/! s/main/main contrib non-free non-free-firmware/ }' /etc/apt/sources.list
  fi
fi

echo "==> [2/6] Configuring signed Debian N1X APT repository..."
install -D -m 0644 "$ROOT/keyring/debian-n1x-archive-keyring.gpg" /usr/share/keyrings/debian-n1x-archive-keyring.gpg
cat > /etc/apt/sources.list.d/debian-n1x.sources <<EOF
Types: deb
URIs: ${APT_URI}
Suites: ./
Signed-By: /usr/share/keyrings/debian-n1x-archive-keyring.gpg
EOF

apt-get update
apt-get install -y \
  ca-certificates curl binutils dpkg-dev zstd python3 kmod initramfs-tools \
  firmware-mediatek firmware-cirrus wireless-regdb alsa-ucm-conf

echo "==> [3/6] Preparing NVIDIA ${NVVER} firmware & userspace packages locally from download.nvidia.com..."
NEED_NV_BUILD=0
if ! dpkg-query -W -f='${Status} ${Version}\n' "nvidia-firmware-n1x-${NVVER}" 2>/dev/null | grep -q "install ok installed ${NVVER}-"; then
  NEED_NV_BUILD=1
fi
if ! dpkg-query -W -f='${Status} ${Version}\n' "nvidia-userspace-n1x" 2>/dev/null | grep -q "install ok installed ${NVVER}-"; then
  NEED_NV_BUILD=1
fi

if [[ "$NEED_NV_BUILD" -eq 1 ]]; then
  NV_TMP="$(mktemp -d)"
  OUT="$NV_TMP" NVVER="$NVVER" "$ROOT/scripts/build-nvidia-userspace-deb.sh" --download
  apt-get install -y \
    "$NV_TMP/nvidia-firmware-n1x-${NVVER}_${NVVER}-1_all.deb" \
    "$NV_TMP/nvidia-userspace-n1x_${NVVER}-1_arm64.deb"
  rm -rf "$NV_TMP"
else
  echo "    NVIDIA ${NVVER} firmware & userspace packages are already installed."
fi

echo "==> [4/6] Installing N1X kernel, headers, platform support, and ISP8 camera DKMS from APT..."
apt-get install -y \
  n1x-laptop-support \
  linux-image-n1x-debian \
  linux-headers-n1x-debian \
  n1x-camera-dkms

# Install KDE Wallet PAM module if Plasma screenlocker is present
if dpkg-query -W -f='${Status}\n' libkscreenlocker6 2>/dev/null | grep -q "install ok installed"; then
  apt-get install -y libpam-kwallet5 || true
fi

echo "==> [5/6] Extracting speaker DSP/EQ and camera CCU firmware from Windows partition (if present)..."
if command -v n1x-extract-speaker-firmware >/dev/null 2>&1; then
  n1x-extract-speaker-firmware --auto || \
    echo "    (Skipped automatic CS35L56 speaker DSP extraction; run 'sudo n1x-extract-speaker-firmware <win-dir>' manually if needed.)"
fi
if command -v n1x-extract-camera-firmware >/dev/null 2>&1; then
  n1x-extract-camera-firmware --auto || \
    echo "    (Skipped automatic camera CCU firmware extraction; run 'sudo n1x-extract-camera-firmware <win-dir>' manually if needed.)"
fi

echo "==> [6/6] Configuring bootloader kernel parameters..."
if [[ -d /etc/default/grub.d ]] || [[ -f /etc/default/grub ]]; then
  mkdir -p /etc/default/grub.d
  cat > /etc/default/grub.d/90-debian-n1x.cfg <<EOF
# Required kernel parameters for NVIDIA N1X laptops (Lenovo Yoga Pro 9 15N1X11)
GRUB_CMDLINE_LINUX_DEFAULT="\${GRUB_CMDLINE_LINUX_DEFAULT} ${N1X_CMDLINE}"
EOF
  if command -v update-grub >/dev/null 2>&1; then
    update-grub
  fi
fi

# Sync /boot/debian/ if using a dual-boot systemd-boot XBOOTLDR layout
if [[ -d /boot/debian ]]; then
  install -D -m 0755 "$ROOT/scripts/sync-boot-debian-hook.sh" /etc/kernel/postinst.d/zz-sync-boot-debian
  install -D -m 0755 "$ROOT/scripts/sync-boot-debian-hook.sh" /etc/initramfs/post-update.d/zz-sync-boot-debian
  for vmlinuz in /boot/vmlinuz-*-n1x-debian; do
    [[ -f "$vmlinuz" ]] || continue
    krel="${vmlinuz#/boot/vmlinuz-}"
    /etc/kernel/postinst.d/zz-sync-boot-debian "$krel"
  done
fi

echo ""
echo "======================================================================"
echo " Debian Sid N1X setup complete!"
echo " Reboot into the N1X kernel (you can unplug any external USB keyboard)."
echo " Future updates arrive via standard: sudo apt update && sudo apt upgrade"
echo "======================================================================"
