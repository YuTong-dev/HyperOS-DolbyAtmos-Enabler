#!/system/bin/sh
# HyperOS-DolbyAtmos-Enabler — Action Script (KernelSU / APatch / Magisk 28+)
# Runs a live diagnostic verification of feature XML, properties, vendor DMS, and AudioFlinger DAP state.

MODDIR="${0%/*}"

echo "=============================================="
echo "  HyperOS Dolby Atmos Enabler — Live Status   "
echo "=============================================="

if [ -f "$MODDIR/install_info.txt" ]; then
    echo "[1/5] Install Info"
    cat "$MODDIR/install_info.txt"
    echo ""
fi

DEVICE_NAME="$(getprop ro.product.device 2>/dev/null)"
echo "[2/5] Device Feature Flag (support_dolby)"
FOUND_XML=0
for part in product system system_ext vendor; do
    xml="/${part}/etc/device_features/${DEVICE_NAME}.xml"
    if [ -f "$xml" ]; then
        FOUND_XML=1
        LINE="$(grep 'name="support_dolby"' "$xml" 2>/dev/null | head -n 1 | sed 's/^[ \t]*//')"
        if echo "$LINE" | grep -q '>true<'; then
            echo "  OK  : $xml -> $LINE"
        else
            echo "  WARN: $xml -> ${LINE:-missing} (check metamodule/overlay)"
        fi
    fi
done
[ "$FOUND_XML" -eq 0 ] && echo "  INFO: No device_features/${DEVICE_NAME}.xml found"
echo ""

echo "[3/5] Active Dolby System Properties"
for prop in \
    ro.vendor.dolby.dax.version \
    ro.vendor.audio.dolby.dax.support \
    vendor.audio.dolby.control.support \
    ro.vendor.audio.dolby.fade_switch \
    ro.vendor.audio.sfx.scenario \
    ro.vendor.audio.smartPA.number \
    persist.vendor.audio.dolbysurround.enable; do
    val="$(getprop "$prop" 2>/dev/null)"
    printf "  %-42s = %s\n" "$prop" "${val:-<unset>}"
done
echo ""

echo "[4/5] Vendor Dolby HAL & Tuning"
if ps -ef 2>/dev/null | grep -v grep | grep -q "dolby\.dms"; then
    echo "  OK  : vendor.dolby.dms service is running"
else
    echo "  WARN: vendor.dolby.dms process not found"
fi
if [ -f /vendor/etc/dolby/dax-default.xml ]; then
    SIZE="$(wc -c < /vendor/etc/dolby/dax-default.xml 2>/dev/null | tr -d ' ')"
    echo "  OK  : /vendor/etc/dolby/dax-default.xml (${SIZE} bytes)"
elif [ -f /odm/etc/dolby/dax-default.xml ]; then
    SIZE="$(wc -c < /odm/etc/dolby/dax-default.xml 2>/dev/null | tr -d ' ')"
    echo "  OK  : /odm/etc/dolby/dax-default.xml (${SIZE} bytes)"
else
    echo "  WARN: dax-default.xml not found under /vendor or /odm"
fi
echo ""

echo "[5/5] Live AudioFlinger DAP Engine Status"
if command -v dumpsys >/dev/null 2>&1; then
    DAP_BLOCK="$(dumpsys media.audio_flinger 2>/dev/null | grep -B 6 -A 5 'name: DAP' | head -n 14)"
    if [ -z "$DAP_BLOCK" ]; then
        echo "  WARN: DAP effect not found in AudioFlinger"
    else
        STATE_LINE="$(echo "$DAP_BLOCK" | grep -E '^[[:space:]]*[0-9]{5}[[:space:]]+[0-9]{3}[[:space:]]' | head -n 1)"
        echo "  Raw : ${STATE_LINE:-<unparsed>}"
        if echo "$STATE_LINE" | grep -qE '[[:space:]]y[[:space:]]+n[[:space:]]*$'; then
            echo "  PASS: Dolby Atmos DAP is ENABLED and processing audio!"
        elif echo "$STATE_LINE" | grep -qE '[[:space:]]y[[:space:]]+y[[:space:]]*$'; then
            echo "  INFO: Dolby Atmos DAP is ENABLED (currently suspended/idle)"
        else
            echo "  WARN: Dolby Atmos DAP is DISABLED (Enabled=n) — reboot or check metamodule."
        fi
    fi
else
    echo "  (dumpsys unavailable)"
fi

echo "=============================================="
echo "  Tip: After a HyperOS OTA update, re-flash   "
echo "  this module to re-patch the new ROM XML.    "
echo "=============================================="
