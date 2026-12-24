# NVIDIA 620.85.02 Firmware Package (`nvidia-firmware-n1x-620.85.02`)

This package owns only the 5 proprietary NVIDIA `620.85.02` firmware images
required by the matching `nvidia.ko` / `nvidia-modeset.ko` open kernel modules
on NVIDIA N1X / GB10 (GB20B) platforms:

- `/usr/lib/firmware/nvidia/620.85.02/display-t264-dce.bin`
- `/usr/lib/firmware/nvidia/620.85.02/gsp_ga10x.bin`
- `/usr/lib/firmware/nvidia/620.85.02/gsp_tu10x.bin`
- `/usr/lib/firmware/nvidia/620.85.02/ucodes_ga10x.bin`
- `/usr/lib/firmware/nvidia/620.85.02/ucodes_tu10x.bin`

## Why a separate package?

Keeping these 5 version-scoped firmware blobs in a dedicated Debian package:

1. Avoids any file conflict with Debian's official firmware packages
   (`firmware-mediatek`, `firmware-cirrus`, `wireless-regdb`,
   `firmware-nvidia-graphics`, `firmware-misc-nonfree`).
2. Allows multiple `linux-image-*-n1x-debian` kernel releases to be installed
   side-by-side as boot fallbacks without colliding on `/usr/lib/firmware/`.
3. Avoids bundling proprietary NVIDIA binaries inside the source git repository.

## Sourcing the firmware blobs

Run `scripts/build-nvidia-userspace-deb.sh` on NVIDIA's official
`src/NVIDIA-Linux-aarch64-620.85.02.run` archive (which automatically stages
the 5 `.bin` blobs into `firmware/nvidia-620.85.02/`), verify them with:

```bash
(cd firmware/nvidia-620.85.02 && sha256sum -c ../../packaging/nvidia-firmware-n1x/SHA256SUMS)
```

Then run `scripts/build-support-packages.sh` to build
`out/nvidia-firmware-n1x-620.85.02_620.85.02-1_all.deb`.
