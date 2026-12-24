#!/bin/sh
# Optional local hook for dual-boot systems where systemd-boot loads Debian
# kernels from /boot/debian/{vmlinuz,initrd.img}-<version> on an XBOOTLDR ESP.
#
# Install into:
#   /etc/kernel/postinst.d/zz-sync-boot-debian
#   /etc/initramfs/post-update.d/zz-sync-boot-debian
set -e

version="${1:-}"
[ -n "$version" ] || exit 0
[ -d /boot/debian ] || exit 0

if [ -f "/boot/vmlinuz-${version}" ]; then
	cp -f "/boot/vmlinuz-${version}" "/boot/debian/vmlinuz-${version}"
fi
if [ -f "/boot/initrd.img-${version}" ]; then
	cp -f "/boot/initrd.img-${version}" "/boot/debian/initrd.img-${version}"
fi
exit 0
