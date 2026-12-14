# Changelog

## v1.0.0 (2026-12-15)

### Added
- **动态 `device_features/<device>.xml` 修补**：安装时自动检测当前设备代号，通过零依赖 POSIX / BusyBox `awk` 无系统开启 `<bool name="support_dolby">true</bool>`（兼容缺失自动补全、重复刷入幂等、不误伤 `support_dolby_version_brighten`）。
- **澎湃 OS 杜比控制属性注入 (`system.prop`)**：补齐 `ro.vendor.audio.dolby.dax.support`、`vendor.audio.dolby.control.support`、`ro.vendor.audio.dolby.fade_switch`、`ro.vendor.audio.sfx.scenario`、`ro.vendor.audio.sfx.independentequalizer`、`persist.vendor.audio.dolbysurround.enable`，唤醒 `miui-services.jar` 中的 `DolbyEffectController` 与完整杜比控制链。
- **SmartPA 扬声器通道数自动探测**：仅当 ROM 未预设 `ro.vendor.audio.smartPA.number` 时，自动从 sysfs SmartPA 节点或 `/vendor/etc/dolby/dax-default.xml` 探测双扬/四扬数量（避免硬编码误伤不同规格设备）。
- **KernelSU v2 / v3 (`meta-overlayfs`) 原生兼容**：内置 `system/` 占位标记与 `u:object_r:system_file:s0` SELinux 上下文设置，确保 `product/` 分区 Overlay 稳定同步进 `modules.img`。
- **一键实时诊断 (`action.sh`)**：在 KernelSU / APatch / Magisk 28+ 点击「操作 / Action」直接验证 `support_dolby`、属性、`vendor.dolby.dms` 以及 `dumpsys media.audio_flinger` 中 `DAP` 引擎的 `State=003 / Enabled=y` 激活状态。
- **实机验证**：已在 联想拯救者 Y700 四代 (`TB322FC`) 移植小米澎湃 OS 3 (`OS3.0.307.0.WPYCNXM` / Android 16) + KernelSU v3.2.5 + `meta-overlayfs 1.3.1` + SELinux Enforcing 实测通过，`DAP` 从 `State: 000 / Enabled: n` 恢复为 `State: 003 / Enabled: y`。
