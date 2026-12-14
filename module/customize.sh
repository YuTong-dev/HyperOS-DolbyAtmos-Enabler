#!/system/bin/sh
# HyperOS-DolbyAtmos-Enabler — Universal HyperOS 2/3 (Android 15/16) Installer
# Supports Magisk, KernelSU (v1/v2/v3 + meta-overlayfs / magic_mount), and APatch.
#
# Dynamically patches the current device's HyperOS device_features/<device>.xml
# to enable support_dolby=true and injects required Dolby Atmos control properties,
# waking up the device's stock /vendor Dolby DAP engine & acoustic tuning.

SKIPUNZIP=0

ui_print "=============================================="
ui_print "     HyperOS Dolby Atmos Enabler (DAX/DAP)    "
ui_print "=============================================="

# 1. Locate reliable AWK binary (BusyBox preferred)
BUSYBOX_BIN=""
for candidate in \
    /data/adb/ksu/bin/busybox \
    /data/adb/magisk/busybox \
    /data/adb/ap/bin/busybox; do
    if [ -x "$candidate" ]; then
        BUSYBOX_BIN="$candidate"
        break
    fi
done
if [ -z "$BUSYBOX_BIN" ] && ! command -v awk >/dev/null 2>&1; then
    abort "! Cannot find awk/busybox. Please update Magisk / KernelSU / APatch."
fi

run_awk() {
    if [ -n "$BUSYBOX_BIN" ]; then
        "$BUSYBOX_BIN" awk "$@"
    else
        awk "$@"
    fi
}

PATCH_AWK="$MODPATH/common/patch_feature.awk"
[ -f "$PATCH_AWK" ] || abort "! Missing $PATCH_AWK in module archive."

# 2. Detect root framework & Magisk mirror (if available)
MIRROR=""
ROOT_FW="Magisk"
if [ "$KSU" = "true" ]; then
    ROOT_FW="KernelSU"
    ui_print "- Root framework : KernelSU (ver=${KSU_VER_CODE:-unknown})"
    if [ -d /data/adb/metamodule ]; then
        ui_print "- Metamodule     : detected"
    elif [ "${KSU_VER_CODE:-0}" -ge 20000 ]; then
        ui_print "! Notice: KernelSU v2+/v3+ requires a mount metamodule (e.g. meta-overlayfs)"
        ui_print "  for product/system overlays to take effect."
    fi
elif [ "$APATCH" = "true" ]; then
    ROOT_FW="APatch"
    ui_print "- Root framework : APatch"
else
    ui_print "- Root framework : Magisk"
    if command -v magisk >/dev/null 2>&1; then
        M_PATH="$(magisk --path 2>/dev/null)"
        if [ -n "$M_PATH" ] && [ -d "$M_PATH/.magisk/mirror" ]; then
            MIRROR="$M_PATH/.magisk/mirror"
        fi
    fi
fi

API_LEVEL="$(getprop ro.build.version.sdk 2>/dev/null)"
DEVICE_NAME="$(getprop ro.product.device 2>/dev/null)"
VENDOR_DEVICE="$(getprop ro.product.vendor.device 2>/dev/null)"
HYPER_VER="$(getprop ro.mi.os.version.name 2>/dev/null)"
[ -z "$HYPER_VER" ] && HYPER_VER="$(getprop ro.miui.ui.version.name 2>/dev/null)"
DAX_VER="$(getprop ro.vendor.dolby.dax.version 2>/dev/null)"

ui_print "- Device         : ${DEVICE_NAME:-unknown} (vendor=${VENDOR_DEVICE:-unknown})"
ui_print "- System         : API ${API_LEVEL:-unknown} (${HYPER_VER:-HyperOS/MIUI})"

# 3. Pre-flight check for stock /vendor Dolby Atmos HAL & tuning
HAS_DMS=0
HAS_DAP_LIB=0
DAX_XML=""

for f in \
    /vendor/bin/hw/vendor.dolby.dms.service \
    /vendor/bin/hw/vendor.dolby.hardware.dms@2.0-service \
    /vendor/bin/hw/vendor.dolby.hardware.dms@1.0-service; do
    if [ -f "$f" ]; then
        HAS_DMS=1
        break
    fi
done

for f in \
    /vendor/lib64/soundfx/libswdapaidl.so \
    /vendor/lib64/soundfx/libswdap.so \
    /vendor/lib/soundfx/libswdap.so; do
    if [ -f "$f" ]; then
        HAS_DAP_LIB=1
        break
    fi
done

for f in \
    /vendor/etc/dolby/dax-default.xml \
    /odm/etc/dolby/dax-default.xml; do
    if [ -f "$f" ]; then
        DAX_XML="$f"
        break
    fi
done

if [ "$HAS_DMS" -eq 1 ] || [ "$HAS_DAP_LIB" -eq 1 ] || [ -n "$DAX_XML" ]; then
    ui_print "- Vendor Dolby   : detected (${DAX_VER:-DAX})"
    [ -n "$DAX_XML" ] && ui_print "- Tuning profile : $DAX_XML"
else
    ui_print "! Warning: No vendor Dolby Atmos HAL/tuning detected under /vendor."
    ui_print "  This module activates an existing vendor Dolby DAP engine and does"
    ui_print "  not bundle proprietary Dolby libraries. Continuing installation..."
fi

# 4. Dynamically locate and patch device_features/<device>.xml
# Build deduplicated candidate device codenames (handles ported ROMs where
# ro.product.device differs from ro.product.vendor.device).
CANDIDATE_DEVICES=""
for d in "$DEVICE_NAME" "$VENDOR_DEVICE"; do
    [ -n "$d" ] || continue
    case " $CANDIDATE_DEVICES " in
        *" $d "*) ;;
        *) CANDIDATE_DEVICES="$CANDIDATE_DEVICES $d" ;;
    esac
done

PATCHED_LIST=""
PATCHED_COUNT=0

patch_one_feature_xml() {
    part="$1"
    dev="$2"
    rel_path="${part}/etc/device_features/${dev}.xml"

    # Prefer unmounted mirror source under Magisk when available
    src="/${rel_path}"
    if [ -n "$MIRROR" ] && [ -f "${MIRROR}/${rel_path}" ]; then
        src="${MIRROR}/${rel_path}"
    fi
    [ -f "$src" ] || return 1

    # On Magisk, /product and /system_ext overlays may live under /system/<part> if top-level
    # partition symlinks point into /system; KernelSU meta-overlayfs expects top-level <part>/.
    if [ "$KSU" = "true" ] || [ "$APATCH" = "true" ]; then
        dst_dir="$MODPATH/${part}/etc/device_features"
    else
        case "$part" in
            system) dst_dir="$MODPATH/system/etc/device_features" ;;
            *)      dst_dir="$MODPATH/system/${part}/etc/device_features" ;;
        esac
    fi

    mkdir -p "$dst_dir" || abort "! Failed to create $dst_dir"
    dst="${dst_dir}/${dev}.xml"
    tmp="${dst}.tmp"

    if ! run_awk -f "$PATCH_AWK" "$src" > "$tmp"; then
        rm -f "$tmp"
        abort "! Failed to patch $src"
    fi

    # Verify non-empty valid patched output
    if [ ! -s "$tmp" ] || \
       ! grep -q 'name="support_dolby">true</bool>' "$tmp" || \
       ! grep -q '</features>' "$tmp"; then
        rm -f "$tmp"
        abort "! Validation failed after patching $src"
    fi

    mv -f "$tmp" "$dst" || abort "! Failed to write $dst"
    chmod 0644 "$dst"
    chcon u:object_r:system_file:s0 "$dst" 2>/dev/null || true

    PATCHED_COUNT=$((PATCHED_COUNT + 1))
    PATCHED_LIST="${PATCHED_LIST} /${rel_path}"
    ui_print "- Patched        : /${rel_path} (support_dolby -> true)"
    return 0
}

for dev in $CANDIDATE_DEVICES; do
    for part in product system system_ext vendor; do
        patch_one_feature_xml "$part" "$dev"
    done
done

if [ "$PATCHED_COUNT" -eq 0 ]; then
    ui_print "! Warning: No device_features/<device>.xml found for:${CANDIDATE_DEVICES:- (none)}"
    ui_print "  System Dolby properties (system.prop) will still be applied."
fi

# 5. Dynamically detect SmartPA speaker count (only when ROM leaves it unset)
EXISTING_PA="$(getprop ro.vendor.audio.smartPA.number 2>/dev/null)"
DETECTED_PA=""
if [ -z "$EXISTING_PA" ]; then
    # Count I2C SmartPA instances in sysfs (e.g. aw882xx_smartpa, tas256x, tfa98xx, cs35l41)
    PA_CNT=0
    for drv in /sys/bus/i2c/drivers/*smartpa* /sys/bus/i2c/drivers/*aw88* /sys/bus/i2c/drivers/*tas25* /sys/bus/i2c/drivers/*tfa98* /sys/bus/i2c/drivers/*cs35l*; do
        [ -d "$drv" ] || continue
        for node in "$drv"/*-*; do
            [ -e "$node" ] || continue
            PA_CNT=$((PA_CNT + 1))
        done
        [ "$PA_CNT" -gt 0 ] && break
    done

    if [ "$PA_CNT" -eq 2 ] || [ "$PA_CNT" -eq 4 ]; then
        DETECTED_PA="$PA_CNT"
    elif [ -n "$DAX_XML" ]; then
        CH_VAL="$(grep 'endpoint_type="speaker"' "$DAX_XML" 2>/dev/null | head -n 1 | sed -n 's/.*output_channels="\([0-9]*\)".*/\1/p')"
        if [ "$CH_VAL" = "2" ] || [ "$CH_VAL" = "4" ]; then
            DETECTED_PA="$CH_VAL"
        fi
    fi

    if [ -n "$DETECTED_PA" ]; then
        printf '\n# Auto-detected SmartPA speaker count\nro.vendor.audio.smartPA.number=%s\n' "$DETECTED_PA" >> "$MODPATH/system.prop"
        ui_print "- SmartPA count  : $DETECTED_PA (auto-detected)"
    fi
else
    ui_print "- SmartPA count  : $EXISTING_PA (from ROM)"
fi

# 6. Ensure system/ directory exists so KernelSU v2/v3 meta-overlayfs metainstall.sh
# always relocates product/ & system_ext/ overlays into modules.img!
mkdir -p "$MODPATH/system/etc"
echo "HyperOS-DolbyAtmos-Enabler" > "$MODPATH/system/etc/.hyperos_dolby_enabler"

# 7. Permissions & SELinux contexts
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
for part in system product system_ext vendor; do
    if [ -d "$MODPATH/$part" ]; then
        set_perm_recursive "$MODPATH/$part" 0 0 0755 0644
        chcon -R u:object_r:system_file:s0 "$MODPATH/$part" 2>/dev/null || true
    fi
done

# 8. Write install summary for action.sh diagnostics
cat > "$MODPATH/install_info.txt" <<EOF
installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)
root_framework=${ROOT_FW}
device=${DEVICE_NAME:-unknown}
vendor_device=${VENDOR_DEVICE:-unknown}
sdk=${API_LEVEL:-unknown}
hyperos=${HYPER_VER:-unknown}
dax_version=${DAX_VER:-unknown}
dax_xml=${DAX_XML:-none}
patched_xmls=${PATCHED_LIST:-none}
smartpa_count=${DETECTED_PA:-${EXISTING_PA:-unset}}
EOF
chmod 0644 "$MODPATH/install_info.txt"

ui_print "----------------------------------------------"
ui_print "- Installation complete! Reboot to activate."
ui_print "  After reboot, tap 'Action' in your root app"
ui_print "  to verify DAP State=003 / Enabled=y live."
ui_print "=============================================="
