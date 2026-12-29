# Hackintosh — i7-9700 · ASUS TUF Z370 · RX 6650 XT

[![macOS](https://img.shields.io/badge/macOS-Ventura%2013.7.8%20(untested)-blue?logo=apple)](Ventura-13.7.8/README-Ventura-13.7.8.md)
[![OpenCore](https://img.shields.io/badge/OpenCore-1.0.8-lightgrey)](https://github.com/acidanthera/OpenCorePkg)

> OpenCore EFI and configuration for a Coffee Lake desktop build.
>
> The checked-in `OC/` folder targets **Ventura 13.7.8** on OpenCore 1.0.8. It passes the matching `ocvalidate`, but has **not been boot-tested**. The last configuration confirmed on real hardware is release [v1.0.3](../../releases/tag/v1.0.3) (Monterey 12.7.3).

![System info screenshot](Pictures/system-Monterey-12.3.7.png)

---

## Hardware

| Component | Model |
|---|---|
| CPU | Intel Core i7-9700 (8C/8T · 3.0 GHz · 4.7 GHz Turbo) |
| Motherboard | ASUS TUF Z370-PLUS GAMING |
| GPU | Fighter AMD Radeon RX 6650 XT 8 GB GDDR6 |
| RAM | Kingston HyperX Predator RGB DDR4 3200 MHz 16 GB × 2 (XMP 3200; OC @ 3733 MHz) |
| Storage | 500 GB NV1 M.2 2280 NVMe SSD |
| PSU | Corsair TX550M 80 PLUS Gold |
| Display | LG 34UM58-P 34″ 21:9 UltraWide WQHD IPS |
| Keyboard | Logitech G610 Orion Blue |
| Mouse | Logitech G502 HERO |

---

## What works / what doesn't

Recorded on Monterey (v1.0.3); not yet re-verified on Ventura 13.7.8.

| Feature | Status | Notes |
|---|---|---|
| Graphics (RX 6650 XT) | ✅ | H.264 & HEVC hardware encode/decode |
| Sleep / Wake | ✅ | |
| USB 3.1 | ✅ | |
| Ethernet | ✅ | |
| Wi-Fi | ✅ | |
| Bluetooth / Handoff | ✅ | |
| Audio | ✅ | |
| CPU frequency scaling | ✅ | |
| HiDPI | ✅ | See screenshot below |
| iGPU (UHD 630) | ❌ | Was disabled in BIOS. The current config includes headless injection; see BIOS settings |

---

## BIOS settings

Key settings:

- CFG Lock → **Disabled** (required: `AppleXcpmCfgLock` is off, so macOS will not boot with it locked)
- CSM → **Disabled**
- EHCI / XHCI Hand-off → **Enabled**
- Above 4G Decoding → **Enabled**
- Re-Size BAR Support → **Enabled** (`ResizeAppleGpuBars=0` shrinks the BAR for macOS only)
- iGPU Multi-Monitor → **Enabled**, with the display still on the RX 6650 XT
- VT-d → either (`DisableIoMapper` is on)

---

## Installation

Follow the [OpenCore Vanilla Desktop Guide](https://dortania.github.io/OpenCore-Install-Guide/) — specifically the **Coffee Lake** section. This config targets a desktop dGPU-only setup (no iGPU output), so:

1. Download the latest release EFI from the [Releases](../../releases) page.
2. Mount your EFI partition and replace the existing EFI folder.
3. Apply the BIOS settings above.
4. Boot from the USB installer and install macOS normally.

### USB maker (Windows)

[`USB-Maker/`](USB-Maker) builds a bootable OpenCore USB from this repo's `BOOT` and `OC`, plus one or more macOS installers (Monterey 12, Ventura 13, Sonoma 14, Sequoia 15) downloaded from Apple.

1. Download and extract the whole repo, then run `USB-Maker/START.bat`. Python 3 is required.
2. Confirm the USB drive (4-256 GB). **The whole drive is erased.**
3. Pick the macOS versions, then boot the drive and choose one in the OpenCore menu.

These are online installers, so a wired connection is needed during installation. Sonoma and later no longer support the Broadcom Wi-Fi card natively.

> ⚠️ **Generate your own SMBIOS serials** before first boot. Never share MLB / ROM / Serial values publicly. The checked-in `OC/Config.plist` intentionally leaves these values blank.

---

## Disclaimer

This repository is a personal compatibility reference for one hardware build. It is not a universal EFI, and it does not include Apple software or any private serial identifiers. Review the OpenCore documentation, generate your own SMBIOS values, and back up your current EFI before using any file from this repository.

---

## Benchmarks

![Geekbench scores](Pictures/geekbench.png)

- CPU: https://browser.geekbench.com/v6/cpu/5200659
- GPU compute: https://browser.geekbench.com/v6/compute/1868101

---

## HiDPI

![HiDPI](Pictures/hidpi.png)

---

## Releases

| Tag | OpenCore | macOS |
|---|---|---|
| [v1.0.3](../../releases/tag/v1.0.3) | 0.9.8 | Monterey 12.7.3 (21H1015) |
| [v1.0.2](../../releases/tag/v1.0.2) | 0.8.4 | Monterey 12.6 (21G115) |
| [v1.0.1](../../releases/tag/v1.0.1) | 0.8.1 | Monterey |
| [v1.0](../../releases/tag/v1.0) | 0.5.3 | Pre-release |

---

## License

MIT — feel free to use this config as a reference. If it helps you, a ⭐ is appreciated.
