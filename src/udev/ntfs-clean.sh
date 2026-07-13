#!/usr/bin/env bash
#
# ntfs-clean.sh — clear the NTFS "dirty" flag on a freshly plugged volume.
#
# Run synchronously from a udev RUN rule, BEFORE the desktop automounter
# (udisks/GVfs) tries to mount the device. A dirty NTFS makes the kernel ntfs3
# driver refuse to mount it ("error mounting ... wrong fs type / bad superblock"),
# which is what produced the old "500GB1" failure popup.
#
# ntfsfix only rewrites metadata that is actually broken, so on a clean volume
# it is a fast no-op. It never formats, deletes, or runs destructive checks.

set -uo pipefail
export PATH=/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin
LOGFILE="/var/log/safe-drives.log"
DEV="${1:-}"
[ -z "$DEV" ] && exit 0
[ -e "$DEV" ] || exit 0
echo "[$(date "+%F %T")] ntfs-clean: $DEV" >>"$LOGFILE"
if ntfsfix "$DEV" >>"$LOGFILE" 2>&1; then
    echo "[$(date "+%F %T")] ntfs-clean OK: $DEV" >>"$LOGFILE"
else
    echo "[$(date "+%F %T")] ntfs-clean returned $? (continuing): $DEV" >>"$LOGFILE"
fi
exit 0
