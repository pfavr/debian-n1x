# Debian Sid for Lenovo Yoga Pro 9 15N1X11 (`83SR` / NVIDIA N1X)

Turnkey Debian Sid (`arm64`) kernel, platform integration, audio DSP, and signed
APT repository for **NVIDIA N1X (`GB10`/`GB20B`)** laptops — developed and
hardware-verified on the **Lenovo Yoga Pro 9 15N1X11 (`83SR`)**.

* **Zero non-N1X patch bloat:** Strips ~630 unrelated Snapdragon/CachyOS patches, keeping only the **76 clean N1X kernel patches** organized into 4 explicit upstream-lifecycle tiers (`patches/01-*` .. `04-*`).
* **100% license-clean repository:** No proprietary NVIDIA userspace/GSP blobs or Windows DriverStore binaries are redistributed in git or in the public APT repository; `install-debian-n1x.sh` fetches NVIDIA's official `.run` installer directly from `download.nvidia.com` and extracts camera/speaker DSP tuning files locally from your Windows partition (read-only).
* **Seamless `apt upgrade` updates:** Includes a GPG-signed APT repository and `linux-image-n1x-debian` / `linux-headers-n1x-debian` meta-packages.

---

## Hardware Support Status (`Lenovo Yoga Pro 9 15N1X11` / `83SR`)

| Subsystem | Status | Provided by |
|---|---|---|
| **GPU, 3.8K OLED, Panel Replay, Auto 60/165 Hz & USB4 Docks** (`GB20B` + DisplayID 2.0 `4.0..507.5 nits` eDP AUX brightness + eDP 1.5 Panel Replay/AUX-less ALPM `~3.8–5.1 W` idle + KDE power-profile 60/165 Hz switching + DP tunnels) | Working | `linux-image-7.4.0-7.5pre-n1x-debian` (`620.85.02` open modules + `nvidia-0017` Panel Replay + upstream PR `#1572` DPMS fix) + `n1x-laptop-support` (`n1x-display-refresh`) + locally built `nvidia-firmware-n1x-620.85.02` & `nvidia-userspace-n1x` |
| **Wi-Fi 7 & Bluetooth 5.4** (MediaTek `MT7925` `14c3:7925`) | Working | Official Debian `firmware-mediatek` + `wireless-regdb` |
| **Quad-Speaker SoundWire Audio + Stereo DSP/EQ** (`MT8901` + `CS42L43` + `CS35L56` `17aa:3805`) | Working | `n1x-laptop-support` (ALSA UCM2 + WirePlumber rules + `n1x-extract-speaker-firmware` left/right EQ) + Debian `firmware-cirrus` |
| **Integrated 8 MP / 4K@30fps Webcam** (`MT8991` ISP8 Pass-1 + Pass-2 + `OV08X40` + idle power-off) | Working | [`pfavr/n1x-camera`](https://github.com/pfavr/n1x-camera) (`n1x-camera-dkms` `1.1.2-1` + `n1x-extract-camera-firmware`) |
| **Camera Side Privacy Switch** (`SW_CAMERA_LENS_COVER`) | Working | Mainline `ideapad-laptop` (`IDEA4003` + `WMIU` `0x0c`/`0x0d` on `7.5`) / `lenovo-arm64-vpc` (`7.3.6`) + `n1x_cam` |
| **ForcePad + Yoga Pen Gen 2** (`WACF2205` `04F3:3355`) | Working (**Sent upstream**) | `02-upstream-submitted/0001-HID-recognize-Win8-PTPHQA-...` |
| **Suspend-to-Idle (`s2idle` / DRIPS deep sleep)** | Working (`~0.94 W` measured) | `01-n1x-soc-base` + `03-upstream-staged/0001-nvme-pci-...` |
| **Full Hibernation (Suspend-to-Disk)** | Working (**arm64 PoC & ACPI TAD fixes upstream-ready**) | `02-upstream-submitted/0004-arm64-hibernate-...` + `linux-7.5` `ACPI: TAD` `_CWS` fix + `04-local-workarounds/0002-iommu-arm-smmu-v3-...` + `nvidia-0011`/`0013` |
| **SoC Power Limits (`PL1`/`PL2`) & Accurate Thermal Zones** | Working (**Thermal fix sent upstream**) | `02-upstream-submitted/0003-ACPI-thermal-...` + `spbm` hwmon + `n1x-spbm-power` |
| **Dual-Fan RPM, Thermal Profiles, 80% Battery Care, Mic-Mute LED & Keyboard Backlight OSD** | Working | Mainline `ideapad-laptop` + `lenovo-wmi-{gamezone,other,hotkey-utilities}` (`7.5` default) / `lenovo-arm64-vpc` (`7.3.6` fallback) |
| **CPU CPPC Frequency Scaling** | Working | `n1x-laptop-support` (`71-n1x-cppc.rules`) |
| **Linux `7.5` Default Kernel (`7.4.0-7.5pre-n1x-debian`) + `7.3.6` Fallback** | Default & Packaged | `linux-image-n1x-debian` -> `linux-image-7.4.0-7.5pre-n1x-debian` (`linux-image-7.3.6-n1x-debian` kept in APT as fallback) |

---

## Fresh Debian Sid Installation Guide (Step by Step)

### 1. Install standard Debian (`arm64`) using an external USB keyboard
Can the official Debian `arm64` netinst USB installer boot on this laptop? **Yes:**
* UEFI GOP (`simpledrm`), all USB-C ports (`PNP0D15` firmware-managed xHCI), the NVMe SSD (`PNP0A08` ECAM), and Wi-Fi 7 (`mt7925e` + bundled `firmware-mediatek`) all work out of the box in the standard Debian `arm64` installer.
* Only the **built-in laptop keyboard and ForcePad** require the N1X `NVDA0200` I2C patches — so plug in any **external USB keyboard** during the Debian netinst installation and first boot.
* Install Debian Testing/Sid (`arm64` netinst) and upgrade `/etc/apt/sources.list` (or `/etc/apt/sources.list.d/debian.sources`) to `sid`.

### 2. Run the 1-command N1X post-install bootstrap
Boot into your fresh Debian Sid system (still with the external USB keyboard attached) and run:

```bash
curl -fsSL https://raw.githubusercontent.com/pfavr/debian-n1x/main/install-debian-n1x.sh | sudo bash
```

*(Or `git clone https://github.com/pfavr/debian-n1x.git && cd debian-n1x && sudo ./install-debian-n1x.sh`.)*

What `install-debian-n1x.sh` does automatically:
1. Enables Debian `contrib non-free non-free-firmware`.
2. Installs `/usr/share/keyrings/debian-n1x-archive-keyring.gpg` and adds the GPG-signed `debian-n1x` APT repository.
3. Downloads NVIDIA's official `NVIDIA-Linux-aarch64-620.85.02.run` from `download.nvidia.com` and packages `nvidia-firmware-n1x-620.85.02` + `nvidia-userspace-n1x` locally.
4. Installs `linux-image-n1x-debian`, `linux-headers-n1x-debian`, `n1x-laptop-support`, and `n1x-camera-dkms` via `apt`.
5. Temporarily mounts your Windows NTFS partition **read-only** (if still present on the SSD) to extract the Cirrus `CS35L56` left/right speaker EQ tunings (`n1x-extract-speaker-firmware --auto`) and camera CCU firmware (`n1x-extract-camera-firmware --auto`).
6. Configures the required N1X kernel command-line parameters in GRUB (`console=tty0 acpi=nospcr initcall_blacklist=simpledrm_platform_driver_init pci=hpbussize=0x20`).

### 3. Reboot
Reboot into `7.4.0-7.5pre-n1x-debian` (Linux `7.5`) and unplug the external USB keyboard — internal keyboard, ForcePad + stylus, 3.8K OLED brightness (`4.0..507.5 nits`), GPU acceleration, thermal profiles (`low-power`/`balanced`/`performance`), dual-fan RPM telemetry, stereo DSP speakers, microphone, Wi-Fi 7, `s2idle` sleep, and 4K@30fps webcam are all ready.

Future kernel, camera DKMS, and platform updates arrive through standard APT:
```bash
sudo apt update && sudo apt upgrade
```

---

## Optional Features

* **Enable ~80% Battery Conservation Mode (`IDEA4003`):**
  Toggle live in KDE Plasma / GNOME Power settings, via `/sys/class/power_supply/BAT0/charge_types`, or persist across boots with:
  ```bash
  sudo systemctl enable --now lenovo-conservation-mode.service
  ```
* **Configure automatic 60 Hz / 165 Hz KDE power-profile switching:**
  By default, `n1x-display-refresh.service` switches `eDP-1` to `60 Hz` in `power-saver` and on battery in `balanced` (saving an additional `~1.0–1.7 W` on top of Panel Replay), and to `165 Hz` on AC in `balanced` and in `performance`. Edit `/etc/default/n1x-display-refresh` to customize thresholds or set `ENABLED=0`.
* **Inspect or tune SoC `PL1`/`PL2` power limits:**
  Edit `/etc/default/n1x-spbm-power` and run `sudo n1x-spbm-power apply` (check live telemetry with `n1x-spbm-power status` or `sensors`).
* **Install the Linux `7.3.6` fallback kernel side-by-side (`7.3.6-n1x-debian`):**
  The default `linux-image-n1x-debian` meta-package tracks our Linux `7.5` kernel (`7.4.0-7.5pre-n1x-debian`, using mainline `drivers/platform/lenovo/` `ideapad-laptop` `IDEA4003` + `lenovo-wmi-*`). Our `7.3.6-n1x-debian` kernel remains available in APT as an optional side-by-side fallback:
  ```bash
  sudo apt-get install linux-image-7.3.6-n1x-debian linux-headers-7.3.6-n1x-debian
  ```
* **Custom `systemd-boot` dual-boot setups:**
  If you manage `systemd-boot` manually instead of GRUB (note that with a separate ESP `/efi` and XBOOTLDR `/boot`, `systemd-boot` reads `default` from `/efi/loader/loader.conf`), pass these kernel parameters in your boot entry:
  ```text
  console=tty0 acpi=nospcr initcall_blacklist=simpledrm_platform_driver_init pci=hpbussize=0x20
  ```

---

## 4-Tier Upstream-First Patch Architecture

See **[UPSTREAMING.md](UPSTREAMING.md)** for full details and live `lore.kernel.org` submission links:

* **`patches/01-n1x-soc-base/`** — Core NVIDIA/MediaTek N1X SoC enablement patches (`NVDA*` pinctrl, I2C, SPI, xHCI v2, FFA EC, Power Wrap, SoundWire, USB4/Thunderbolt, GPU SMMU). Dropped piece by piece as NVIDIA lands N1X SoC support in mainline.
* **`patches/02-upstream-submitted/`** — Mainline patches already submitted by us to `lore.kernel.org` (ForcePad/Pen `0x000d00c5` HID Digitizers PTPHQA series + `ACPI: thermal` N1X `PSYS`/`PSOC` power zone filter).
* **`patches/03-upstream-staged/`** — Mainline-ready patches waiting for NVIDIA's base N1X ACPI platform drivers to land upstream (`nvme-pci` simple suspend on `NVDA6210`+`NVDA0200`, plus the `linux-7.5/` 7-patch `drivers/platform/lenovo/` ARM64 + `IDEA4003` series).
* **`patches/04-local-workarounds/`** — Temporary local glue (`83SR` `_OSI`, `arm-smmu-v3` hibernate restore awaiting Pranjal Shrivastava's upstream sleep series, `xhci-mtk-v2` sleep fix, `spbm` hwmon, and `7.3.x` `lenovo-arm64-vpc`).

---

## Building All Packages from Source

```bash
sudo apt-get install -y build-essential patch flex bison bc libncurses-dev \
  libssl-dev libelf-dev libdw-dev dwarves zstd debhelper dpkg-dev rsync kmod cpio python3 curl
```

Place `linux-7.3.6.tar.xz` and `NVIDIA-kernel-module-source-620.85.02.tar.xz` in `src/`, then run:

```bash
./scripts/apply-patches-and-configure.sh --fresh
./scripts/build-nvidia-userspace-deb.sh --download
./scripts/build-support-packages.sh
./scripts/build-debian-kernel.sh

# Optional: build the Linux 7.5 merge-window kernel + NVIDIA 620.85.02 packages:
./scripts/build-linux-7.5.sh
```

## License
Packaging scripts and original kernel patches in this repository are licensed under **GPL-2.0-only** (except `mt8901-soundwir` ALSA UCM2 files under `BSD-3-Clause` and NVIDIA open-gpu-kernel-modules patches under `GPL-2.0 OR MIT`).
