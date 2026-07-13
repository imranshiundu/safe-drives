# Architecture

`safe-drives` is a thin software layer wrapped around the (closed, unflashable)
USB bridge. It does three jobs: **mount safely on plug**, **eject safely on
demand**, and **watch the hardware**.

## Data flow on plug (NTFS)

```
USB disk plugged
      |
      v
udev 99-safe-drives.rules
  - matches ID_FS_TYPE==ntfs on ACTION==add
  - UDISKS_IGNORE=1   (stops udisks2 from also trying + failing)
  - RUN+= writes the device path to /run/safe-drives/ntfs-device
  - SYSTEMD_WANTS=safe-drive-automount.service
      |
      v
systemd safe-drive-automount.service (oneshot, as root, host namespace)
      |
      v
safe-mount.sh
  1. read device from /run/safe-drives/ntfs-device (udev does not forward
     device properties into the unit's environment, so we pass it via a file)
  2. ntfsfix  (idempotent metadata repair of the dirty flag)
  3. mount -t ntfs3 -o force,rw,uid=1000,...,x-gvfs-show
     ->  /media/<user>/<label|uuid>
```

### Why the in-kernel ntfs3 driver (not ntfs-3g)
ntfs-3g is a **FUSE daemon**. When the automount service (a oneshot) finishes,
systemd tears down the unit's cgroup and kills the leftover ntfs-3g daemon,
which **unmounts the filesystem**. The in-kernel `ntfs3` driver has no daemon,
so the mount survives the service exiting. `ntfsfix` clears the dirty flag so
`ntfs3` mounts cleanly (`force` covers any residual logfile issue). ntfs-3g is
only a fallback if the `ntfs3` module is missing.

Non-NTFS volumes (exFAT/vfat/ext4) are left to udisks2, which mounts them
fine; `eject-all` and `drive-health` still cover them.

## Eject

`safe-eject.sh <target>` resolves a mountpoint/device/label, `sync`s, then
unmounts (lazy fallback if busy).

`eject-all.sh` enumerates `lsblk TRAN=usb`, syncs, unmounts every partition of
every such disk, then `udisksctl power-off` (passwordless via polkit). After it
runs, all external USB drives are cleanly detached.

## Health

`drive-health.sh` runs on a 6h timer (plus 2 min after boot). For each USB disk
it probes `smartctl -d sat`, falls back to no `-d`, and reports the
failure-relevant attributes, appending to `/var/log/safe-drives-health.log`.

## Privilege model

The hot-path scripts run as root but are invoked passwordless via:
- sudoers: `%sudo NOPASSWD: <four scripts>` (nothing else)
- polkit: active local session may power-off/eject removable drives

## Why this is safe for data

- `ntfsfix` only rewrites filesystem *metadata*; it never formats, deletes, or
  runs a destructive `chkdsk`. On a clean volume it is a fast no-op.
- Mounts are read/write but owned by the desktop user; no data is touched.
- Eject always `sync`s first, so unplugging after it completes is safe.

## Layout

```
src/safe-mount.sh          generic mounter (+ NTFS repair)
src/safe-eject.sh          eject one drive
src/eject-all.sh           eject every USB drive (+ power off)
src/drive-health.sh        S.M.A.R.T. scan for all USB disks
src/udev/99-safe-drives.rules
src/systemd/safe-drive-automount.service
src/systemd/drive-health.{service,timer}
src/sudoers.d/safe-drives
src/polkit/50-safe-drives.rules
src/shell/aliases.sh       shell aliases (eject-all, eject, mount, health)
install.sh                 deploy everything
```
