# HyperOS Dolby Atmos Enabler

**English** | [简体中文](README.md)

[![CI Tests](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/actions/workflows/test.yml/badge.svg)](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A universal systemless module for **Xiaomi HyperOS 2 / HyperOS 3 (Android 15 / 16)** — especially **cross-device ported ROMs** (such as **Lenovo Legion Y700 Gen 4 `TB322FC`** running ported Xiaomi Pad HyperOS 3) — that wakes up the device's **stock `/vendor` Dolby Atmos (DAX / DAP) audio engine and acoustic speaker tuning**. Compatible with **Magisk / KernelSU (including v3 `meta-overlayfs`) / APatch**.

> **Compliance Notice**: This repository contains **ONLY open-source shell/AWK scripts, build tools, and tests**. It does **NOT** bundle any proprietary Dolby binaries, tuning profiles, or vendor/ROM XML files. It strictly activates the stock Dolby HAL and tuning already present in your device's `/vendor` partition.

---

## Why Do Speakers Sound Flat & Tinny on Ported HyperOS ROMs?

On devices like the **Lenovo Legion Y700 Gen 4 (`TB322FC`)** running a Xiaomi Pad 8 Pro (`piano`) HyperOS 3 port, the speakers often sound thin, hollow, and lifeless compared to stock ZUXOS/ZUI.

Live inspection of `AudioFlinger` and `/vendor` reveals that **the hardware and stock acoustic tuning are completely intact, but HyperOS leaves Dolby Atmos switched off**:

1. **Stock vendor stack is alive**:
   - Dual Awinic `aw88461` SmartPA amplifiers + factory impedance calibration (`/mnt/vendor/persist/factory/audio/aw_cali.bin`) work normally.
   - Stock `/vendor/bin/hw/vendor.dolby.dms.service` (`DAX3`) and the 90 KB speaker tuning file `/vendor/etc/dolby/dax-default.xml` (20-band `audio-optimizer`, `virtual-bass-mode=3`, 8-band `bass-mbdrc`, sibilance suppression, and landscape/portrait stereo virtualizer) are loaded into `AudioFlinger`.
2. **Root cause (two disabled switches)**:
   - `/product/etc/device_features/<device>.xml` (e.g., `piano.xml`) ships with `<bool name="support_dolby">false</bool>`.
   - Key properties (`ro.vendor.audio.dolby.dax.support=true`, `vendor.audio.dolby.control.support=true`, etc.) are missing, causing `DolbyEffectController` in `miui-services.jar` to skip initialization at boot.
3. **Result**:
   - Even if Settings → Sound & touch → Sound effects displays "Dolby Atmos", `dumpsys media.audio_flinger` shows the `DAP` effect stuck at **`State: 000 / Enabled: n`** (completely bypassed). Even moving the Graphic EQ sliders does nothing, leaving the tiny tablet drivers playing raw, uncompensated PCM audio.

---

## Verified Before / After (Real Device)

Tested on **Lenovo Legion Y700 Gen 4 (`TB322FC`)** + HyperOS 3 (`OS3.0.307.0.WPYCNXM` / Android 16) + KernelSU v3.2.5 + `meta-overlayfs 1.3.1` + SELinux Enforcing.

| Check | Before (Port Default) | After (With This Module) |
|---|---|---|
| `device_features/piano.xml` | `<bool name="support_dolby">false</bool>` | `<bool name="support_dolby">true</bool>` (systemless overlay) |
| `ro.vendor.audio.dolby.dax.support` | `<unset>` | `true` |
| `vendor.audio.dolby.control.support` | `<unset>` | `true` |
| `AudioFlinger` `DAP` Effect | `State: 000` / **`Enabled: n`** (bypassed) | `State: 003` / **`Enabled: y`** (active globally) |
| Graphic EQ in Sound Effects | No audible change | Real-time processing through stock Dolby DAP |

---

## Key Features

- **Dynamic On-Device Patching**: Auto-detects `ro.product.device` / `ro.product.vendor.device` and patches the device's own `device_features/<device>.xml` on the fly with zero-dependency POSIX/BusyBox `awk` (idempotent, XML-validated, preserves all other flags including `support_dolby_version_brighten`).
- **Auto SmartPA Speaker Count Detection**: Only sets `ro.vendor.audio.smartPA.number` if unset by the ROM, reading the actual count (`2` or `4`) from sysfs SmartPA nodes or `dax-default.xml`.
- **KernelSU v2 / v3 (`meta-overlayfs`) Ready**: Automatically includes a lightweight `system/` marker and sets `u:object_r:system_file:s0` SELinux contexts so `meta-overlayfs` always migrates `product/` overlays into `modules.img`.
- **One-Tap Live Diagnostics (`action.sh`)**: Tap **Action** in KernelSU / APatch / Magisk 28+ to verify `support_dolby`, system properties, `vendor.dolby.dms`, and live `AudioFlinger` `DAP` status (`State=003 / Enabled=y`).
- **100% Systemless & Reversible**: Uninstall and reboot to restore stock ROM state cleanly.

---

## Installation

> **KernelSU v2 / v3 Users**: Make sure you have an official mount metamodule installed (such as [`meta-overlayfs`](https://github.com/KernelSU-Modules-Repo/meta-overlayfs)) before flashing, otherwise `product/` overlays will not mount.

1. Download the latest `HyperOS-DolbyAtmos-Enabler-vX.Y.Z.zip` from [Releases](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/releases).
2. Flash it in **KernelSU / Magisk / APatch** and **reboot**.
3. Tap **Action** on the module card (or run `su -c "dumpsys media.audio_flinger | grep -B 6 -A 5 'name: DAP'"`) to confirm `Enabled: y` / `State: 003`.

---

## Local Build & Testing

Requires Python 3.8+ (standard library only):

```bash
# Run full unit test suite
python3 tests/test_enabler.py

# Build flashable module ZIP into dist/
python3 scripts/build.py
```

---

## Related Projects

- [**HyperOS-AppleFont-Adapter**](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter) — Universal dynamic Apple PingFang (SC/TC/HK) + SF Pro + SF Mono font adapter for HyperOS 2 / 3 (Android 15 / 16).

## License

Released under the [MIT License](LICENSE).
