# Changelog

## v0.1.0 (2026-07-13)

Initial release of `safe-drives`.

### Features
- **Generic auto-mount** via a udev rule + systemd oneshot. Any NTFS volume
  that is plugged in is repaired (`ntfsfix`, metadata-only) and mounted
  read/write at `/mnt/auto/<label|uuid>`, owned by the desktop user and shown
  in the file manager via `x-gvfs-show`. Non-NTFS volumes are left to udisks2.
- **`safe-eject.sh`** — safely eject one drive by mountpoint, device, or label;
  syncs first and lazy-unmounts if busy.
- **`eject-all.sh`** — the hurry button: syncs, unmounts every partition of
  every USB disk, and powers the devices off (passwordless via polkit). After
  it runs, all external USB drives are safe to unplug.
- **`drive-health.sh`** — S.M.A.R.T. scan (via `smartctl -d sat`) for every USB
  disk, reporting the failure-relevant attributes (reallocated/pending sectors,
  CRC/cable errors, unclean removals, temperature, shock events) and warning on
  bad sectors or high CRC counts. Runs on a 6h systemd timer.
- **Narrow privileges**: sudoers grants `%sudo` NOPASSWD for exactly the four
  scripts; polkit lets the active session power off/eject removable drives. No
  general passwordless sudo.
- **`install.sh`** deploys everything and removes the predecessor per-drive
  setup.

### Safety
- Only filesystem metadata is repaired; no format, delete, or destructive
  `chkdsk`. Deep NTFS corruption still needs `chkdsk /f` on Windows.

## v0.1.1 (unreleased fixes)
- udev rule now hands the device path to the automount service via
  `/run/safe-drives/ntfs-device` (SYSTEMD_WANTS does not forward udev device
  properties to the unit environment).
- NTFS is mounted with the in-kernel `ntfs3` driver instead of ntfs-3g, because
  a FUSE (ntfs-3g) daemon is killed when the oneshot automount service exits,
  which unmounts the filesystem. ntfs3 has no daemon and survives.
- Mount location changed from `/mnt/auto` to `/media/<user>` so the file
  manager reliably shows the drive in its sidebar (x-gvfs-show is not always
  propagated by ntfs-3g).
