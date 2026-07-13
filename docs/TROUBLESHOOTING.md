# Troubleshooting

## "error mounting" still appears for an NTFS drive
- Our udev rule sets `UDISKS_IGNORE=1` for NTFS so udisks2 should *not* try. If
  you still see the popup, the rule may not be loaded: `sudo udevadm
  control --reload-rules && sudo udevadm trigger`. Re-plug the drive.
- Run the mounter manually to see the real error:
  `sudo /usr/local/sbin/safe-mount.sh /dev/sdXN`
  Logs: `tail -f /var/log/safe-drives.log`

## Drive mounts but does not show in the file manager
- It mounts under `/mnt/auto/<label|uuid>` with `x-gvfs-show`, so it should
  appear in the sidebar / "Other Locations" in Files (Nautilus). If not, the
  label/uuid may have changed; check `ls /mnt/auto/`.
- You can always reach it directly at `/mnt/auto/<label|uuid>`.

## `eject-all` says "powered off" but the LED stays on
- Some bridges ignore `udisksctl power-off`. The filesystem is still cleanly
  unmounted (that is what matters); the LED is cosmetic. Just unplug.

## `eject-all` / `eject` prompts for a password
- The sudoers file may not be installed or has wrong permissions (must be 0440):
  `sudo install -m 0440 src/sudoers.d/safe-drives /etc/sudoers.d/safe-drives`
- The polkit rule for passwordless power-off lives at
  `/etc/polkit-1/rules.d/50-safe-drives.rules` (install.sh puts it there).

## Health check says "no USB drives connected"
- The disk is detected via `lsblk TRAN=usb`. Some exotic bridges report a
  different transport; `lsblk -d -o NAME,TRAN` shows what is seen. If TRAN is
  not `usb`, edit the matching in `drive-health.sh` / `eject-all.sh` (e.g. add
  `fc`/`sata` as needed).

## `UDMA_CRC_Error_Count` is high
- This almost always means a **bad USB cable or bridge**, not a failing disk.
  Replace the cable / enclosure. The platters can be perfectly healthy (check
  Reallocated/Pending = 0). Our system keeps the drive usable, but the cable is
  the root cause of the corruption and dirty flags.

## NTFS still will not mount after repair
- The volume may have real corruption beyond the dirty flag. The only fully
  correct repair is `chkdsk /f` on Windows. `ntfsfix` is Linux-only metadata
  repair and intentionally does not do everything `chkdsk` does. Back up data
  first, then run `chkdsk` on a Windows machine.
