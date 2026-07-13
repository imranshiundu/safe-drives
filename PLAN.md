# Plan

Goal: a reliable, zero-friction workflow for removable USB drives on a laptop
where the user is often in a hurry, disconnects drives without ejecting, owns
several drives, and does not want to think about it.

## Problem statement

1. Unplugging an NTFS drive without ejecting marks the volume **dirty**.
2. Next plug, the kernel `ntfs3` driver refuses to mount it -> "error mounting".
3. The physical USB bridge is cheap and produces **CRC errors** on the wire, which
   can corrupt data and also trip the dirty flag.
4. The user wants to just disconnect; manually ejecting each drive is friction.

## Design principles

- **Do not touch user data.** Only repair filesystem *metadata* (`ntfsfix`), never
  format, never delete, never run destructive `chkdsk`.
- **Be filesystem-agnostic.** NTFS gets the dirty-flag repair; everything else just
  mounts. Eject works for all.
- **One command to leave.** `eject-all` flushes + unmounts + powers off every
  removable USB disk.
- **Watch the hardware.** S.M.A.R.T. via `smartctl -d sat` catches the cable/bridge
  CRC errors that actually cause the pain.
- **No passwords in the hot path.** sudoers + polkit grant only the narrow
  privileges the scripts need.

## Components

1. `safe-mount.sh` — called by udev on plug. Repairs NTFS, mounts at
   `/mnt/auto/<label|uuid>` with the desktop user as owner and `x-gvfs-show` so it
   appears in the file manager.
2. `safe-eject.sh` — resolve a target (mountpoint/device/label) and unmount it,
   lazy-unmount fallback if busy.
3. `eject-all.sh` — enumerate USB disks, sync, unmount all their partitions, power
   them off via `udisksctl`.
4. `drive-health.sh` — for each USB disk, read S.M.A.R.T. (sat bridge), report the
   failure-relevant attributes and warn on CRC / pending / reallocated.
5. udev rule + systemd units — automate mount on plug and health check on a timer.
6. sudoers + polkit — make the hot-path commands passwordless but tightly scoped.

## Milestones (commits)

1. Repo scaffold (LICENSE, README, this plan).
2. `safe-mount.sh` — generic mounter with NTFS repair.
3. `safe-eject.sh` — single-drive safe eject.
4. `eject-all.sh` — eject every USB drive + power off.
5. `drive-health.sh` — generic S.M.A.R.T. scan.
6. udev rule + automount systemd unit.
7. periodic health timer systemd unit.
8. sudoers + polkit passwordless rules.
9. Documentation (architecture, troubleshooting, full README).
10. `install.sh` + shell aliases + CHANGELOG, tag v0.1.0.

## Out of scope

- Flashing/replacing the USB bridge firmware (closed hardware).
- Automatic `chkdsk` (requires Windows); we only do the Linux-safe metadata repair.
- RAID / LVM / encrypted volumes (left for future work).
