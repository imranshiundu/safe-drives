#!/usr/bin/env bash
#
# drive-health.sh — S.M.A.R.T. health scan for every connected USB disk.
#
# The cheap USB-SATA bridges that cause the dirty-flag / corruption problems
# usually still pass S.M.A.R.T. through with `smartctl -d sat`. This script
# scans all USB disks, and for each one reports the attributes that actually
# predict failure or explain flakiness:
#   - Reallocated / Current_Pending / Offline_Uncorrectable  -> bad sectors
#   - UDMA_CRC_Error_Count  -> bad cable / bridge (the usual culprit)
#   - Power-Off_Retract_Count -> unclean removals (dirty flag source)
#   - Temperature / Airflow, G-Sense (shock/drop events)
#
# Output goes to stdout and is appended to /var/log/safe-drives-health.log.
#
set -uo pipefail

LOG="/var/log/safe-drives-health.log"

# USB disks only, and skip 0-size devices (e.g. empty SD card readers).
DISKS="$(lsblk -d -o NAME,TRAN,SIZE -n 2>/dev/null | awk '$2=="usb" && $3!="0B"{print $1}')"

{
    echo "=== Drive health scan $(date '+%F %T') ==="
    if [ -z "$DISKS" ]; then
        echo "no USB drives connected; nothing to check."
        exit 0
    fi

    for d in $DISKS; do
        disk="/dev/$d"

        # Detect the bridge: prefer 'sat'; if that yields nothing, try no -d.
        if smartctl -d sat -i "$disk" >/dev/null 2>&1; then
            BR="-d sat"
        elif smartctl -i "$disk" >/dev/null 2>&1; then
            BR=""
        else
            BR=""
        fi

        attrs="$(smartctl $BR -A "$disk" 2>/dev/null)"
        model="$(smartctl $BR -i "$disk" 2>/dev/null | awk -F: '/Model Number|Device Model|Product:/{gsub(/^ +/,"",$2); print $2; exit}')"
        if [ -z "$attrs" ]; then
            echo
            echo "--- $disk (${model:-unknown}) ---"
            echo "S.M.A.R.T. not available through this bridge; skipped."
            continue
        fi

        overall="$(smartctl $BR -H "$disk" 2>&1 | awk -F: '/test result/{gsub(/^ +| +$/,"",$2); print $2; exit}')"
        echo
        echo "--- $disk (${model:-unknown}) ---"
        echo "SMART overall: ${overall:-unknown}"

        # Parse RAW value (last number before a '(' if present) from cached attrs.
        raw() { printf '%s\n' "$attrs" | awk -v n="$1" '$2==n{for(i=1;i<=NF;i++){if($i ~ /^\(/){print $(i-1); exit}} print $NF}'; }

        echo "$(printf '  %-26s %s' "Reallocated_Sector_Ct" "$(raw Reallocated_Sector_Ct)")"
        echo "$(printf '  %-26s %s' "Current_Pending_Sector" "$(raw Current_Pending_Sector)")"
        echo "$(printf '  %-26s %s' "Offline_Uncorrectable"  "$(raw Offline_Uncorrectable)")"
        echo "$(printf '  %-26s %s' "Reported_Uncorrect"     "$(raw Reported_Uncorrect)")"
        echo "$(printf '  %-26s %s' "UDMA_CRC_Error_Count"   "$(raw UDMA_CRC_Error_Count) (cable/bridge noise if high)")"
        echo "$(printf '  %-26s %s' "Power-Off_Retract_Count" "$(raw Power-Off_Retract_Count) (unclean removals)")"
        echo "$(printf '  %-26s %s' "Airflow_Temperature_Cel" "$(raw Airflow_Temperature_Cel)")"
        echo "$(printf '  %-26s %s' "Temperature_Celsius"    "$(raw Temperature_Celsius)")"
        echo "$(printf '  %-26s %s' "G-Sense_Error_Rate"     "$(raw G-Sense_Error_Rate) (shock/drop events)")"

        warn=""
        v="$(raw Reallocated_Sector_Ct)";  [ -n "$v" ] && [ "$v" != "0" ] && warn+=" REALLOCATED_SECTORS"
        v="$(raw Current_Pending_Sector)"; [ -n "$v" ] && [ "$v" != "0" ] && warn+=" PENDING_SECTORS"
        crc="$(raw UDMA_CRC_Error_Count)"
        [ -n "$crc" ] && [ "$crc" -gt 100 ] && warn+=" HIGH_CRC_ERRORS(cable?)"
        if [ -n "$warn" ]; then
            echo "  WARNINGS:${warn}"
        else
            echo "  No critical warnings."
        fi
    done
    echo
} | tee -a "$LOG"
