#!/system/bin/sh
# HyperOS-DolbyAtmos-Enabler — Clean Uninstall Hook
# All modifications are 100% systemless; removing this module restores stock ROM config on next reboot.
rm -f "${0%/*}/install_info.txt" 2>/dev/null || true
