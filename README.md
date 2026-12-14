# HyperOS Dolby Atmos Enabler

[English](README_EN.md) | **简体中文**

[![CI Tests](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/actions/workflows/test.yml/badge.svg)](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

面向 **小米澎湃 OS 2 / 澎湃 OS 3（Android 15 / 16）**（尤其是 **跨机型移植包**，例如联想拯救者 **Y700 四代 `TB322FC`** 移植小米平板澎湃 OS 3）的通用无系统模块，用于**唤醒被系统屏蔽的设备原厂杜比全景声（Dolby Atmos DAX / DAP）引擎与腔体调音曲线**，兼容 **Magisk / KernelSU（含 v3 `meta-overlayfs`）/ APatch**。

> **合规声明**：本仓库**仅包含纯开源动态配置脚本、构建工具与测试代码，不含任何杜比专有库、原厂调音文件或 ROM XML 固件**。本模块仅负责激活您设备 `/vendor` 分区中**原本就已存在**的原厂杜比 HAL 与调音配置。

---

## 为什么刷了澎湃 OS 移植包后扬声器听起来像“破收音机”？

以 **联想拯救者 Y700 四代（`TB322FC`）** 刷入小米平板 8 Pro（`piano`）移植澎湃 OS 3 为例，很多用户刷完后会觉得外放突然变得**干瘪、发闷、毫无低频和声场**，以为是硬件不行或驱动丢了。

实际上通过底层 `AudioFlinger` 与 `/vendor` 实测排查，**硬件与原厂调音 100% 都在，只是系统把杜比总闸关掉了**：

1. **原厂硬件与调音其实全部完好**：
   - 双艾为 `aw88461` SmartPA 功放与出厂阻抗校准（`/mnt/vendor/persist/factory/audio/aw_cali.bin`）正常工作；
   - 设备原厂 `/vendor/bin/hw/vendor.dolby.dms.service`（`DAX3`）与 90KB 专属腔体调音文件 `/vendor/etc/dolby/dax-default.xml`（包含 **20 段腔体频响补偿 `audio-optimizer`、心理声学虚拟低音 `virtual-bass-mode=3`、8 段低音动态压缩 `bass-mbdrc`、齿音抑制与横竖屏双扬声场拓宽**）均已加载到 `AudioFlinger`。
2. **真正的病根（两处被关掉的开关）**：
   - 移植包 `/product/etc/device_features/<device>.xml`（如 `piano.xml`）里将 `<bool name="support_dolby">` 写成了 **`false`**；
   - 系统缺少 `ro.vendor.audio.dolby.dax.support=true`、`vendor.audio.dolby.control.support=true` 等关键属性，导致 `miui-services.jar` 中的 `DolbyEffectController` 开机直接跳过初始化。
3. **惨烈的实际表现**：
   - 即使打开「设置 → 声音与触感 → 音质音效」表面上显示着“杜比全景声”，底层 `AudioFlinger` 里的杜比引擎 `DAP` 依然处于 **`State: 000 / Enabled: n`**（**完全旁路**），连拖动图形均衡器滑块都没进处理器——扬声器一直在裸放未经任何声学补偿的干声！

---

## 修复前后真机实测对比

测试环境：联想拯救者 Y700 四代（`TB322FC`）+ 澎湃 OS 3（`OS3.0.307.0.WPYCNXM` / Android 16）+ KernelSU v3.2.5 + `meta-overlayfs 1.3.1` + SELinux Enforcing。

| 检查项 | 修复前（移植包默认） | 修复后（本模块生效） |
|---|---|---|
| `device_features/piano.xml` | `<bool name="support_dolby">false</bool>` | `<bool name="support_dolby">true</bool>`（无系统 Overlay） |
| `ro.vendor.audio.dolby.dax.support` | `<未设置>` | `true` |
| `vendor.audio.dolby.control.support` | `<未设置>` | `true` |
| `AudioFlinger` 杜比 `DAP` 引擎 | `State: 000` / **`Enabled: n`**（完全旁路） | `State: 003` / **`Enabled: y`**（全局实时生效） |
| 音质音效 → 图形均衡器 | 拖动无效果 | 实时作用于原厂杜比 `DAP` 引擎 |
| 外放听感 | 干瘪单薄、无低频无声场 | 满血复活原厂 Y700 杜比双扬厚实立体声 |

---

## 项目特性

- **动态修补，不写死单机型**：安装时自动读取当前设备的 `ro.product.device` / `ro.product.vendor.device`，原地用零依赖 POSIX / BusyBox `awk` 无系统修补对应的 `device_features/<device>.xml`，适配各类澎湃 OS 2 / 3 移植包与官包。
- **自动识别扬声器通道数**：仅当 ROM 未设置 `ro.vendor.audio.smartPA.number` 时，自动从 sysfs SmartPA 节点或 `dax-default.xml` 探测双扬/四扬配置，绝不硬编码误伤四扬声器设备。
- **原生兼容 KernelSU v2 / v3 (`meta-overlayfs`)**：自动创建 `system/` 占位标记并修复 `u:object_r:system_file:s0` SELinux 标签，解决纯 `product/` 模块在 `meta-overlayfs` 下被跳过挂载的坑。
- **一键活体诊断 (`action.sh`)**：在 KernelSU / APatch / Magisk 28+ 模块页点 **「操作 / Action」**，自动输出 `support_dolby`、属性、`vendor.dolby.dms` 进程和 `AudioFlinger` 实时 `DAP` 启用结论。
- **零侵入、可随时卸载**：100% Systemless，卸载重启即完全恢复原样。

---

## 安装方法

> **KernelSU v2 / v3 用户必看**：新版 KernelSU 需要先安装官方挂载元模块（如 [`meta-overlayfs`](https://github.com/KernelSU-Modules-Repo/meta-overlayfs)），`product/` 的无系统 Overlay 才会生效。

1. 前往本仓库 [Releases](https://github.com/YuTong-dev/HyperOS-DolbyAtmos-Enabler/releases) 下载最新直刷包 `HyperOS-DolbyAtmos-Enabler-vX.Y.Z.zip`（约 5 KB）。
2. 在 **KernelSU / Magisk / APatch** 的模块页面选择本地安装该 ZIP，**重启设备**。
3. 重启后可打开模块页点击 **「操作 / Action」** 一键核验，看到 `PASS: Dolby Atmos DAP is ENABLED` 即表示原厂杜比已满血唤醒。
4. 如需自定义频段风格，打开 **设置 → 声音与触感 → 音质音效 → 图形均衡器** 调节即可实时生效。

---

## 常见问题

- **什么设备适合用本模块？**
  适用于 `/vendor` 分区**本身包含杜比全景声 HAL**（存在 `/vendor/lib64/soundfx/libswdapaidl.so` 或 `libswdap.so`、`/vendor/etc/dolby/dax-default.xml`、`vendor.dolby.dms` 服务），但在澎湃 OS 2 / 3（特别是跨机型移植包）下未激活的设备。如果设备硬件/底层原本就没有杜比组件，本模块不会凭空植入杜比库。
- **系统 OTA 升级后怎么办？**
  OTA 会更新系统自带的 `device_features/*.xml`，只需重新刷入一次本模块即可基于新版本 ROM 重新动态生成补丁。
- **如何用命令行手动验证 `DAP` 是否真的激活？**
  ```sh
  su -c "dumpsys media.audio_flinger | grep -B 6 -A 5 'name: DAP'"
  ```
  看到状态行为 `00000   003   y   n   y   n`（其中第 5 列 `Enabled` 为 `y`）即确认成功。

---

## 本地构建与测试

需要 Python 3.8+（零第三方依赖）：

```bash
# 运行完整单元测试（含 AWK 修补、幂等性、XML 校验、LF 行尾与 ZIP 打包测试）
python3 tests/test_enabler.py

# 构建直刷 ZIP（输出到 dist/HyperOS-DolbyAtmos-Enabler-<version>.zip）
python3 scripts/build.py
# 或 Windows PowerShell:
.\scripts\build.ps1
```

---

## 相关项目

- [**HyperOS-AppleFont-Adapter**](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter) — 面向澎湃 OS 2 / 3（Android 15 / 16）的苹果苹方（PingFang SC/TC/HK）+ SF Pro + SF Mono 通用动态字体适配模块。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
