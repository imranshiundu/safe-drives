# Safe Drives

A small, opinionated Linux system that makes **any** removable USB drive safe to
use when you are in a hurry and just want to yank the cable.

- **Auto-mounts** any plugged-in drive and, for NTFS, **auto-repairs the "dirty"
  flag** that normally makes Linux refuse to mount it ("error mounting").
- **Safe eject for everything**: one command (`eject-all`) flushes, unmounts and
  powers off *all* removable USB drives, so you can disconnect without corrupting
  anything — even mid-panic.
- **Health monitoring**: reads real S.M.A.R.T. data through the USB bridge
  (including the cable/bridge CRC errors that silently corrupt drives) and logs
  it on a timer.

> Built because unplugging NTFS drives without ejecting marks them dirty, and the
> next plug fails to mount. This wraps the (closed, unflashable) USB bridge in a
> software layer that keeps drives usable and watched.

## Quick start

```bash
sudo ./install.sh
# plug a drive -> it just mounts (NTFS dirty flag auto-fixed)
eject-all          # flush + unmount + power off every USB drive, then unplug
health             # print a S.M.A.R.T. report for all connected drives
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Components

| Path | Purpose |
|------|---------|
| `src/safe-mount.sh` | Generic mounter; repairs NTFS, mounts any FS read/write. |
| `src/safe-eject.sh` | Safely eject one drive (by mountpoint / device / label). |
| `src/eject-all.sh` | Safely eject **all** removable USB drives + power them off. |
| `src/drive-health.sh` | S.M.A.R.T. health scan for every connected USB disk. |
| `src/udev/99-safe-drives.rules` | Triggers the mounter on plug (NTFS). |
| `src/systemd/*` | Automount service + periodic health timer. |
| `src/sudoers.d/safe-drives` | Passwordless sudo for the scripts. |
| `src/polkit/50-safe-drives.rules` | Passwordless power-off for the active session. |

## Status

Working on Ubuntu 24.04 (kernel 6.14, ntfs-3g, systemd-udevd). Requires
`ntfs-3g`, `smartmontools`, `udisks2`.
