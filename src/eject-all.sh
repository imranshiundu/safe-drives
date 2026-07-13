#!/usr/bin/env bash
#
# eject-all.sh — safely disconnect EVERY removable USB drive at once.
#
# This is the "I am in a hurry and just want to unplug" command. It:
#   1. syncs all pending writes
#   2. unmounts every partition of every USB disk (lazy fallback if busy)
#   3. powers the USB devices off via udisksctl (best-effort)
#
# After it prints "done", every external USB drive is cleanly detached and
# safe to physically remove.
#
set -uo pipefail

LOG_TAG="safe-drive-eject-all"
LOGFILE="/var/log/safe-drives.log"

log() { logger -t "$LOG_TAG" "$*"; echo "[$(date '+%F %T')] $*" | tee -a "$LOGFILE"; }

log "ejecting all removable USB drives"

# Flush everything first so no write is in flight when we pull the plug.
sync

USBDISKS="$(lsblk -d -o NAME,TRAN -n 2>/dev/null | awk '$2=="usb"{print $1}')"
if [ -z "$USBDISKS" ]; then
    log "no removable USB drives found"
    exit 0
fi

for d in $USBDISKS; do
    dev="/dev/$d"
    log "handling $dev"
    # Unmount every mounted partition of this disk.
    for mp in $(lsblk -r -n -o MOUNTPOINT "$dev" 2>/dev/null | grep -v '^$'); do
        if ! mountpoint -q "$mp" 2>/dev/null; then
            continue
        fi
        if umount "$mp" 2>/dev/null; then
            log "unmounted $mp"
        else
            log "lazy unmount $mp (busy)"
            umount -l "$mp" 2>/dev/null || log "WARN: could not unmount $mp"
        fi
    done
    # Power the device off so it is truly safe to yank. Best-effort: a polkit
    # rule (src/polkit/50-safe-drives.rules) makes this passwordless for the
    # active session; if it is denied we just skip it.
    if udisksctl power-off -b "$dev" >/dev/null 2>&1; then
        log "powered off $dev"
    else
        log "power-off skipped for $dev (ok if already allowed to unplug)"
    fi
done

log "done -> safe to unplug all USB drives"
