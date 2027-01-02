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
| `platform/x86: ideapad-laptop: Drop unused SERIO_I8042 dependency` (`linux-7.5`, `v2` w/ `Reviewed-by: Rong Zhang`) | `pdx86/for-next` | <https://lore.kernel.org/r/20261227-ideapad-drop-serio-i8042-v2-1-9cd5ff1b7ad9@how.dk> |
| `arm64: hibernate: clean and invalidate pages to PoC across snapshot and restore` (`linux-7.5`; `0004-arm64-hibernate-...` `v2` addressing review feedback: batched `nosync` + `dsb(sy)`, direct-restored/zero pages, `dcache_by_myline_op_nosync civac`, `Fixes: 82869ac57b5d`) | `arm64` / `linux-pm` | <https://lore.kernel.org/r/20270101-arm64-hibernate-poc-v2-1-911d982416e7@how.dk> (`v1`: <https://lore.kernel.org/r/20261227-arm64-hibernate-poc-v1-1-244055d0b6b0@how.dk>) |
| `platform/lenovo: Enable ARM64 builds and Lenovo Yoga Pro 9 15N1X11 (83SR)` (6-patch series `v1`; `v2` awaiting David Cemin's `drivers/platform/lenovo/` move & Rong Zhang's `lenovo-wmi-other` fan series in `pdx86/for-next` before rebasing) | `pdx86/for-next` | <https://lore.kernel.org/r/20261227-lenovo-arm64-83sr-v1-0-8e873b6646fc@how.dk> |
| `ACPI: TAD: Implement .alarm_irq_enable in acpi_tad_rtc_ops`<br>`ACPI: TAD: Fall back to _STV(0) when disabling wake timers` (`linux-7.5/0001-ACPI-TAD-...`, `linux-7.5/0002-ACPI-TAD-...`; 2-patch `v3` series splitting the generic RTC `.alarm_irq_enable` fix from the firmware `_STV(0)` / `_TIV == 0` fallback) | `linux-pm` (`linux-acpi`) | <https://lore.kernel.org/r/20270102-acpi-tad-clear-wake-status-v3-0-db1b928d709f@how.dk> (`v2`: <https://lore.kernel.org/r/20270102-acpi-tad-clear-wake-status-v2-1-be2af997bc19@how.dk>) |
| `irqchip/gic-v3-its: preserve Redistributor LPI tables and caches across hibernation` (`linux-7.5/0003-irqchip-gic-v3-its-...`; early MADT/DT deterministic `memblock` + EFI `kexec` reservation for `RES1` `EnableLPIs` GICs such as ARM GIC-700, PA reconciliation fallback, external `CID >= HCC` `INVALL`, and GICv4.0/v4.1 `GICR_VPROPBASER` restore) | `irqchip` / `arm64` | <https://lore.kernel.org/r/20270102-gic-v3-its-hibernation-v1-1-4cc0f2d896ce@how.dk> |

Once merged into a mainline release we rebase onto, these files are deleted directly.

---

## Tier `03-upstream-staged/` — Ready for Mainline Once N1X Base Lands

These patches are written in canonical mainline style (`checkpatch.pl --strict`
clean, `W=1` verified), but are intentionally held back until NVIDIA's base N1X
ACPI platform/power drivers (`NVDA0200`, `NVDA6210`, `ARM FFH 0x4` EC region)
reach mainline Linux:

1. **`0001-nvme-pci-Use-simple-suspend-on-NVIDIA-N1x-laptops.patch`** (and `linux-7.5/` rebase)
   * **Target:** `linux-nvme@lists.infradead.org` (`drivers/nvme/host/pci.c`)
   * **Why staged:** Selects `NVME_QUIRK_SIMPLE_SUSPEND` via ACPI (`NVDA6210` + `NVDA0200`) across all NVIDIA N1X laptops (measured on Linux `7.5` on `83SR`: **`9.64 W`** average drain / `5120 mWh` over `31.9 min` without quirk vs. **`0.96 W`** average drain / `820 mWh` over `51.3 min` with quirk — a **10.0x reduction**). Held until N1X `Standby-DRIPS` (`NVDA6210`) lands in mainline so the patch solves a reproducible bug on a vanilla mainline kernel.

---

## Tier `04-local-workarounds/` — Temporary Local Glue (Do Not Send As-Is)

| Patch | Upstream Replacement Path |
|---|---|
| `0001-ACPI-OSI-add-Lenovo-Yoga-Pro-9-83SR.patch` | Builds on `01-n1x-soc-base/1106-ACPI-OSI-hide-Windows-2022-...`; fold with N1X `_OSI` submission if still needed upstream. |
| `0002-iommu-arm-smmu-v3-restore-hardware-state-after-hibernation.patch` | Superseded upstream by Pranjal Shrivastava's active `iommu/arm-smmu-v3: Implement Runtime/System Sleep ops` series (`CMDQ_PROD_STOP_FLAG` + MSI restore). |
| `0003-usb-xhci-mtk-v2-ensure-dev-ip-pdn-before-ip-sleep.patch` (+ `linux-7.5` `CMD_CRS` save-state unlatch fix) | Hibernation fixes on top of out-of-tree `1092-usb-xhci-mtk-v2-add-ACPI-power-management-support.patch`. |
| `0004-hwmon-spbm-NVIDIA-GB10-N1x-power-and-thermal-driver.patch` | Tracks Antheas Kapenekakis's `spark_hwmon` (`NVDA8800`/`NVDA8810`, with Jim Martin's Linux 7.3+ `platform_driver` & bounds updates) + N1X `PL1`/`PL2` sysfs cap support until an official NVIDIA N1X power/hwmon driver lands. |
| `0005-platform-arm64-add-lenovo-arm64-vpc-driver.patch` | Used on Linux `7.3.x` (where `CONFIG_ACPI_WMI` still depends on `X86`); replaced on `7.5+` by `03-upstream-staged/linux-7.5/` + mainline `lenovo-wmi-*`. |
| `linux-7.5` `soc: mediatek: power_wrap` SSPM SCMI reprobe across hibernation | Keep `power_wrap` hibernation reprobe with out-of-tree `NVDA6210` (`arm64: hibernate` PoC flush and `irqchip/gic-v3-its` Redistributor LPI/vPE restore are submitted upstream in `02-upstream-submitted/`). |

---

## Tier `01-n1x-soc-base/`, `linux-7.5/`, & `nvidia-620.85.02/`

* **`01-n1x-soc-base/`:** Core NVIDIA/MediaTek N1X SoC enablement patches curated from the DGX Spark / Ubuntu / Omarchy N1X kernel stack (with all non-N1X Qualcomm/CachyOS patches and superseded `1012`/`1119` DMI quirks removed).
* **`patches/linux-7.5/` & `config/config.n1x-arm64-7.5`:** Forward-port onto Linux `7.5` (`19ccdec18fd3`), verifying what has already merged in mainline `7.5`:
  * ARM64 `FFixedHW` FF-A Direct Req2 (`drivers/acpi/arm64/ffh.c`, `offset == 2`)
  * Architecture-independent `CONFIG_ACPI_WMI`, allowing our staged 7-patch `drivers/platform/lenovo/` (`ideapad-laptop` `IDEA4003` + `lenovo-wmi-gamezone` + `lenovo-wmi-other`) series to replace the local `lenovo-arm64-vpc` driver
  * `sbsa_gwdt` system sleep PM ops, `cppc_cpufreq` `auto_sel` hotplug save/restore, `ucsi_init_work` `-EAGAIN` retry (`1083`), and `tb_apple_add_links` cleanup
* **`nvidia-620.85.02/`:** Patches against `NVIDIA/open-gpu-kernel-modules` `620.85.02` enabling eDP 1.5 OLED DPCD target-luminance AUX brightness with DisplayID 2.0 `0x2e` SDR luminance range parsing (`4.0..507.5 nits` in `nvidia-0003`, submitted upstream as [`NVIDIA/open-gpu-kernel-modules#1773`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1773) fixing `#1051`), eDP 1.5 Panel Replay + AUX-less ALPM self-refresh (`nvidia-0017`, building on [`NVIDIA/open-gpu-kernel-modules#1720`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1720) with two-stage full-frame `SU=0` RFB capture, hardware-synchronized DPCD exit polling before clearing `0x1B0`/`0x116`, `nvidia-drm-fb.c` `.dirty = drm_atomic_helper_dirtyfb` for `fbcon` VT console wake (submitted upstream as [`NVIDIA/open-gpu-kernel-modules#1769`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1769)), non-FEC eDP 1.5 Panel Replay, and OpenRM `Xid 16` VBlank watchdog suppression in `_ONE_SHOT_SELF_REFRESH` — reducing whole-laptop KDE idle power to `3.8–5.1 W` on `83SR`), upstream PR [`NVIDIA/open-gpu-kernel-modules#1572`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1572) (`23e0de58`) fixing the 3-second DPMS `Flip event timeout on head 0` / `mode_config.mutex` & dynamic display event-thread locks (`nvidia-0015`), USB4 DisplayPort link retraining, `GB20B` hibernation stability (`nvidia-0011`, `nvidia-0013`), and Linux `7.4`/`7.5` API compatibility via upstream PR [`NVIDIA/open-gpu-kernel-modules#1608`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1608) (`nvidia-0014`) + our submitted PR [`NVIDIA/open-gpu-kernel-modules#1729`](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1729) (`nvidia-0016`, `dma_buf_map_sgt`).
* **Camera (`n1x_cam`):** Maintained separately in **[`pfavr/n1x-camera`](https://github.com/pfavr/n1x-camera)** (`1.1.2` with `ISP3`/`MAE0` SMMU attachment, `IMGSYS` `CG_CLR` ungating before `CCU0` `AID_SID` init, Pass-2 CQ `dc cvac` cache flush, dynamic `i2c-NVDA2810:00` lookup for Omarchy/Arch & Debian, `n1x_ccu.bin` SHA256/MD5 verification, symmetric idle power-off across `s2idle`, and modular `upstream/` `linux-media` RFC layout).
