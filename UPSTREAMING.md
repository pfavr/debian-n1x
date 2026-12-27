# Upstreaming Status & Patch Lifecycle (`debian-n1x`)

Every kernel patch in this repository is organized into four lifecycle directories
under `patches/` so that upstream progress is self-documenting and zero maintainer
time is wasted on premature or out-of-tree-dependent submissions.

---

## Tier `02-upstream-submitted/` — Submitted to Mainline Linux (`lore.kernel.org`)

These patches apply cleanly to mainline `-next` trees without any out-of-tree N1X
dependencies, have been hardware-verified on the Lenovo Yoga Pro 9 15N1X11 (`83SR`),
and are live on `lore.kernel.org`:

| Patch | Subsystem | Lore Link |
|---|---|---|
| `0001-HID-recognize-Win8-PTPHQA-certification-blob-on-Digitizers-page.patch`<br>`0002-selftests-hid-add-test-for-Win8-PTP-with-0x000d00c5-PTPHQA.patch` | `hid/for-next` (`linux-input`) | <https://lore.kernel.org/r/20261224-hid-win8-ptphqa-digitizer-page-v1-0-7b188e5f0fb5@how.dk> |
| `0003-ACPI-thermal-Skip-NVIDIA-N1x-power-telemetry-zones.patch` | `linux-pm` (`linux-acpi`) | <https://lore.kernel.org/r/20261224-acpi-thermal-skip-n1x-power-zones-v1-1-429fdfd2159b@how.dk> |
| `platform/x86: ideapad-laptop: Drop unused SERIO_I8042 dependency` (`linux-7.5`) | `pdx86/for-next` | <https://lore.kernel.org/r/20261227-ideapad-drop-serio-i8042-v1-1-b8424207e52c@how.dk> |
| `arm64: hibernate: clean and invalidate pages to PoC across snapshot and restore` (`linux-7.5`) | `arm64` / `linux-pm` | <https://lore.kernel.org/r/20261227-arm64-hibernate-poc-v1-1-244055d0b6b0@how.dk> |

Once merged into a mainline release we rebase onto, these files are deleted directly.

---

## Tier `03-upstream-staged/` — Ready for Mainline Once N1X Base Lands

These patches are written in canonical mainline style (`checkpatch.pl --strict`
clean, `W=1` verified), but are intentionally held back until NVIDIA's base N1X
ACPI platform/power drivers (`NVDA0200`, `NVDA6210`, `ARM FFH 0x4` EC region)
reach mainline Linux:

1. **`0001-nvme-pci-Use-simple-suspend-on-NVIDIA-N1x-laptops.patch`** (and `linux-7.5/` rebase)
   * **Target:** `linux-nvme@lists.infradead.org` (`drivers/nvme/host/pci.c`)
   * **Why staged:** Selects `NVME_QUIRK_SIMPLE_SUSPEND` via ACPI (`NVDA6210` + `NVDA0200`) across all NVIDIA N1X laptops (measured `0.94 W` average system drain over 45.8 min `s2idle` on `83SR`). Held until N1X `Standby-DRIPS` (`NVDA6210`) lands in mainline so the patch solves a reproducible bug on a vanilla mainline kernel.
2. **`linux-7.5/0001..0007` — `platform/lenovo` ARM64 & `IDEA4003` enablement series**
   * **Target:** `platform-driver-x86@vger.kernel.org` (`pdx86/for-next`, Linux `7.5+`)
   * **Commits:**
     1. `platform/x86: ideapad-laptop: Drop unused SERIO_I8042 dependency`
     2. `platform: Move Lenovo platform drivers to drivers/platform/lenovo` (mirroring `drivers/platform/asus`, enabling `ideapad-laptop`, `lenovo-wmi-gamezone`, `lenovo-wmi-other`, etc. on `ARM64` now that `ACPI_WMI` is arch-independent in `7.5`)
     3. `platform/lenovo: ideapad-laptop: Add support for IDEA4003 ACPI VPC` (`GBMD`/`SBMC` 80% battery conservation mode + `SW_CAMERA_LENS_COVER` privacy switch)
     4. `platform/lenovo: ideapad-laptop: Support WMI keyboard backlight OSD events` (lazy read-only `0x40..0x43` tristate-auto `platform::kbd_backlight` OSD notifications)
     5. `platform/lenovo: wmi-other: Add IDEA4003 to battery hook deconfliction list` (yields battery hook registration cleanly to `ideapad-laptop`)
     6. `platform/lenovo: wmi-other: Expose read-only fan RPM channels without min/max data` (exposes `fan1`/`fan2` RPM via `LWMI_SUPP_GET` when `LENOVO_FAN_TEST_DATA` is absent)
     7. `platform/lenovo: wmi-gamezone: Probe thermal mode when SmartFan version query returns 0` (registers `low-power`/`balanced`/`performance` `platform_profile` via `SMARTFAN_GET` when `0x2B` is stubbed to `0`)
   * **Why staged:** Synchronous EC calls (`FFH offset 0x2` / `acpi_ffh_ffa_direct_req2`) are already in mainline Linux `7.5`, while asynchronous EC notifications (`ARML0002` in `1010-n1x-ffa-ec.patch`) are still pending upstream; `wmi-other` read-only fan exposure will also be scoped as an `83SR` DMI quirk so x86 Legion models with unpopulated `capdata00` slots are unaffected.

---

## Tier `04-local-workarounds/` — Temporary Local Glue (Do Not Send As-Is)

| Patch | Upstream Replacement Path |
|---|---|
| `0001-ACPI-OSI-add-Lenovo-Yoga-Pro-9-83SR.patch` | Builds on `01-n1x-soc-base/1106-ACPI-OSI-hide-Windows-2022-...`; fold with N1X `_OSI` submission if still needed upstream. |
| `0002-iommu-arm-smmu-v3-restore-hardware-state-after-hibernation.patch` | Superseded upstream by Pranjal Shrivastava's active `iommu/arm-smmu-v3: Implement Runtime/System Sleep ops` series (`CMDQ_PROD_STOP_FLAG` + MSI restore). |
| `0003-usb-xhci-mtk-v2-ensure-dev-ip-pdn-before-ip-sleep.patch` (+ `linux-7.5` `CMD_CRS` save-state unlatch fix) | Hibernation fixes on top of out-of-tree `1092-usb-xhci-mtk-v2-add-ACPI-power-management-support.patch`. |
| `0004-hwmon-spbm-NVIDIA-GB10-N1x-power-and-thermal-driver.patch` | Tracks Antheas Kapenekakis's `spark_hwmon` (`NVDA8800`/`NVDA8810`, with Jim Martin's Linux 7.3+ `platform_driver` & bounds updates) + N1X `PL1`/`PL2` sysfs cap support until an official NVIDIA N1X power/hwmon driver lands. |
| `0005-platform-arm64-add-lenovo-arm64-vpc-driver.patch` | Used on Linux `7.3.x` (where `CONFIG_ACPI_WMI` still depends on `X86`); replaced on `7.5+` by `03-upstream-staged/linux-7.5/` + mainline `lenovo-wmi-*`. |
| `linux-7.5` hibernation fixes (`arm64: hibernate` PoC flush, `irqchip/gic-v3-its` LPI `memblock` reservation & ITS cache refresh, `soc: mediatek: power_wrap` SSPM SCMI reprobe) | Keep `power_wrap` with out-of-tree `NVDA6210`; evaluate `arm64: hibernate` and `irqchip/gic-v3-its` against mainline ARM64 hibernation once N1X SoC base is upstream. |

---

## Tier `01-n1x-soc-base/`, `linux-7.5/`, & `nvidia-620.85.02/`

* **`01-n1x-soc-base/`:** Core NVIDIA/MediaTek N1X SoC enablement patches curated from the DGX Spark / Ubuntu / Omarchy N1X kernel stack (with all non-N1X Qualcomm/CachyOS patches and superseded `1012`/`1119` DMI quirks removed).
* **`patches/linux-7.5/` & `config/config.n1x-arm64-7.5`:** Forward-port onto Linux `7.5` (`19ccdec18fd3`), verifying what has already merged in mainline `7.5`:
  * ARM64 `FFixedHW` FF-A Direct Req2 (`drivers/acpi/arm64/ffh.c`, `offset == 2`)
  * Architecture-independent `CONFIG_ACPI_WMI`, allowing our staged 7-patch `drivers/platform/lenovo/` (`ideapad-laptop` `IDEA4003` + `lenovo-wmi-gamezone` + `lenovo-wmi-other`) series to replace the local `lenovo-arm64-vpc` driver
  * `sbsa_gwdt` system sleep PM ops, `cppc_cpufreq` `auto_sel` hotplug save/restore, `ucsi_init_work` `-EAGAIN` retry (`1083`), and `tb_apple_add_links` cleanup
* **`nvidia-620.85.02/`:** Patches against `NVIDIA/open-gpu-kernel-modules` `620.85.02` enabling OLED eDP AUX brightness with DisplayID 2.0 Type VII luminance range parsing (`4.0..507.5 nits` in `nvidia-0003`), upstream PR [`NVIDIA/open-gpu-kernel-modules#1572`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1572) fixing the 3-second DPMS `Flip event timeout on head 0` / `mode_config.mutex` deadlock (`nvidia-0015`), USB4 DisplayPort link retraining, `GB20B` hibernation stability (`nvidia-0011`, `nvidia-0013`), and Linux `7.4`/`7.5` API compatibility via upstream PR [`NVIDIA/open-gpu-kernel-modules#1608`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1608) (`nvidia-0014`) + our submitted PR [`NVIDIA/open-gpu-kernel-modules#1729`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1729) (`nvidia-0016`, `dma_buf_map_sgt`).
* **Camera (`n1x_cam`):** Maintained separately in **[`pfavr/n1x-camera`](https://github.com/pfavr/n1x-camera)** (`1.1.1-1` with dynamic `i2c-NVDA2810:00` lookup for Omarchy/Arch & Debian, `n1x_ccu.bin` SHA256/MD5 verification, symmetric idle power-off across `s2idle`, and modular `upstream/` `linux-media` RFC layout).
