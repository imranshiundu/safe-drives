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

# Ensure all external commands are found even when invoked from a udev RUN
# context, where the environment PATH may be minimal.
export PATH=/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin

LOG_TAG="safe-drive-mount"
LOGFILE="/var/log/safe-drives.log"

log() { logger -t "$LOG_TAG" "$*"; echo "[$(date '+%F %T')] $*" | tee -a "$LOGFILE"; }

DEV="${1:-${DEVNAME:-}}"
# When triggered by udev via SYSTEMD_WANTS, the device properties are not
# forwarded to the unit's environment, so we read the device path that the
# udev rule wrote to this file (with a short retry to cover the race).
if [ -z "$DEV" ] && [ -f /run/safe-drives/ntfs-device ]; then
    for _ in $(seq 1 20); do
        DEV="$(cat /run/safe-drives/ntfs-device 2>/dev/null)"
        [ -n "$DEV" ] && break
        sleep 0.5
    done
fi

UUID="${ID_FS_UUID:-}"
TYPE="${ID_FS_TYPE:-}"
LABEL="${ID_FS_LABEL:-}"

[ -z "$DEV" ] && { log "no device supplied (arg, \$DEVNAME, or /run/safe-drives/ntfs-device)"; exit 1; }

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

# Mount under /media/<primary user>/<label|uuid> — the location the file
# manager reliably shows in its sidebar (unlike /mnt, which needs x-gvfs-show
# that ntfs-3g does not always propagate).
MEDIA_USER="$(ls -1 /home 2>/dev/null | grep -v -e 'lost+found' | head -1)"
MEDIA_USER="${MEDIA_USER:-imran}"
MP="/media/${MEDIA_USER}/${LABEL:-$UUID}"
[ -z "$UUID" ] && MP="/media/${MEDIA_USER}/$(basename "$DEV")"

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
        # Prefer the in-kernel ntfs3 driver: it has no FUSE daemon, so the
        # mount survives the (oneshot) automount service exiting. ntfsfix above
        # has already cleared the dirty flag; `force` covers any residual logfile
        # issue. Falls back to ntfs-3g only if the ntfs3 module is unavailable.
        OPTS="rw,force,uid=1000,gid=1000,umask=000,windows_names,x-gvfs-show,x-gvfs-name=${LABEL:-$UUID}"
        if mount -t ntfs3 -o "$OPTS" "$DEV" "$MP" >>"$LOGFILE" 2>&1; then
            log "OK (ntfs3): $DEV -> $MP"
        elif ntfs-3g "$DEV" "$MP" -o "rw,uid=1000,gid=1000,umask=000,allow_other,windows_names,force,x-gvfs-show,x-gvfs-name=${LABEL:-$UUID}" >>"$LOGFILE" 2>&1; then
            log "OK (ntfs-3g fallback): $DEV -> $MP"
        else
            log "ERROR: NTFS mount failed"; exit 1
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
