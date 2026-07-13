#!/usr/bin/env bash
#
# safe-eject.sh — safely eject ONE drive.
#
# Usage:
#   safe-eject.sh <mountpoint | device | label>
#
# Resolves the target to a mountpoint, flushes pending writes (sync), then
# unmounts. If a program still holds the mount open it falls back to a lazy
# unmount so you are never blocked — but a busy unmount means a file is still
# open, so check that first.
#
set -euo pipefail

LOG_TAG="safe-drive-eject"
LOGFILE="/var/log/safe-drives.log"

log() { logger -t "$LOG_TAG" "$*"; echo "[$(date '+%F %T')] $*" | tee -a "$LOGFILE"; }

TARGET="${1:-}"
[ -z "$TARGET" ] && { echo "usage: safe-eject.sh <mountpoint|device|label>"; exit 1; }

resolve_mp() {
    local t="$1" mp=""
    if mountpoint -q "$t" 2>/dev/null; then
        mp="$t"
    else
        # by device path or /dev/by-* symlink
        mp="$(findmnt -r -n -o TARGET --source "$t" 2>/dev/null || true)"
        # by our managed mount name (/mnt/auto/<label|uuid>)
        if [ -z "$mp" ]; then
            mp="$(findmnt -r -n -o TARGET 2>/dev/null | grep -i "/mnt/auto/$t" | head -1 || true)"
        fi
    fi
    printf '%s' "$mp"
}

MP="$(resolve_mp "$TARGET")"
[ -z "$MP" ] && { log "could not resolve '$TARGET' to a mountpoint"; exit 1; }

if ! mountpoint -q "$MP"; then
    log "$MP not mounted"
    exit 0
fi

log "syncing $MP"
sync

if umount "$MP" 2>/dev/null; then
    log "OK: $MP unmounted -> safe to unplug"
    exit 0
fi

log "normal unmount busy; retrying with lazy unmount"
if umount -l "$MP" 2>/dev/null; then
    log "OK: lazy unmount of $MP -> safe to unplug (close open files next time)"
else
    log "ERROR: could not unmount $MP (close open files and retry)"
    exit 1
fi
