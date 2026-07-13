#!/usr/bin/env bash
#
# safe-mount.sh — generic safe mounter for a plugged-in block device.
#
# Designed to be triggered by udev (reads DEVNAME / ID_FS_UUID / ID_FS_TYPE /
# ID_FS_LABEL from the environment). Can also be called manually:
#   safe-mount.sh /dev/sdc4
#
# Behaviour:
#   * waits for the device node to settle
#   * for NTFS: runs ntfsfix (idempotent metadata repair of the dirty flag)
#   * mounts read/write at /mnt/auto/<label|uuid> owned by the desktop user
#   * passes x-gvfs-show so it appears in the file manager sidebar
#
# It never formats, deletes, or runs destructive checks.
#
set -euo pipefail

LOG_TAG="safe-drive-mount"
LOGFILE="/var/log/safe-drives.log"

log() { logger -t "$LOG_TAG" "$*"; echo "[$(date '+%F %T')] $*" | tee -a "$LOGFILE"; }

DEV="${1:-${DEVNAME:-}}"
UUID="${ID_FS_UUID:-}"
TYPE="${ID_FS_TYPE:-}"
LABEL="${ID_FS_LABEL:-}"

[ -z "$DEV" ] && { log "no device supplied (arg or \$DEVNAME)"; exit 1; }

# Resolve identity if not provided by the caller/udev.
[ -z "$UUID" ] && UUID="$(blkid -o value -s UUID "$DEV" 2>/dev/null || true)"
[ -z "$TYPE" ] && TYPE="$(blkid -o value -s TYPE "$DEV" 2>/dev/null || true)"
[ -z "$LABEL" ] && LABEL="$(blkid -o value -s LABEL "$DEV" 2>/dev/null || true)"

# Wait for the device node (udev may fire before it is fully present).
for _ in $(seq 1 30); do
    [ -e "$DEV" ] && break
    sleep 1
done
[ -e "$DEV" ] || { log "ERROR: device $DEV never appeared"; exit 1; }

MP="/mnt/auto/${LABEL:-$UUID}"
[ -z "$UUID" ] && MP="/mnt/auto/$(basename "$DEV")"

if mountpoint -q "$MP"; then
    log "$MP already mounted"
    exit 0
fi

# NTFS dirty-flag repair. ntfsfix only rewrites metadata that is actually
# broken, so running it on a clean volume is a fast no-op.
if [ "${TYPE:-}" = "ntfs" ]; then
    log "ntfsfix $DEV"
    if ntfsfix "$DEV" >>"$LOGFILE" 2>&1; then
        log "ntfsfix OK"
    else
        log "ntfsfix returned $? (continuing anyway)"
    fi
fi

mkdir -p "$MP"

case "${TYPE:-}" in
    ntfs)
        OPTS="rw,uid=1000,gid=1000,umask=000,allow_other,windows_names,force,x-gvfs-show,x-gvfs-name=${LABEL:-$UUID}"
        if ntfs-3g "$DEV" "$MP" -o "$OPTS" >>"$LOGFILE" 2>&1; then
            log "OK: $DEV -> $MP"
        else
            log "ERROR: ntfs-3g mount failed"; exit 1
        fi
        ;;
    vfat|exfat)
        OPTS="rw,uid=1000,gid=1000,umask=000,allow_other,x-gvfs-show,x-gvfs-name=${LABEL:-$UUID}"
        if mount -o "$OPTS" "$DEV" "$MP" >>"$LOGFILE" 2>&1; then
            log "OK: $DEV -> $MP"
        else
            log "ERROR: mount failed"; exit 1
        fi
        ;;
    *)
        OPTS="rw,allow_other,x-gvfs-show,x-gvfs-name=${LABEL:-$UUID}"
        if mount -o "$OPTS" "$DEV" "$MP" >>"$LOGFILE" 2>&1; then
            log "OK: $DEV -> $MP"
        else
            log "ERROR: mount failed (unsupported FS: ${TYPE:-unknown})"; exit 1
        fi
        ;;
esac
