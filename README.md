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

After `install.sh` and a new shell (or `source ~/.bash_aliases`), the aliases
are:

| Command | What it does |
|---------|--------------|
| `mount-drive [dev]` | Mount a device now (same as the automounter). |
| `eject <mp\|dev\|label>` | Safely eject one drive. |
| `eject-all` | Safely eject **every** USB drive + power off. |
| `health` | S.M.A.R.T. report for all connected USB disks. |

## How it works

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the full data flow, and
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for fixes.

In short: a udev rule fires `safe-mount.sh` on NTFS plug (after `ntfsfix`), the
systemd timer runs `drive-health.sh` every 6h, and `eject-all.sh` cleanly
detaches everything. Privileges are narrowly scoped (sudoers + polkit) so no
password is needed in the hot path.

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

## Requirements

- Linux with systemd + udev (Ubuntu 24.04 tested)
- `ntfs-3g`, `smartmontools`, `udisks2`
- A USB bridge that passes S.M.A.R.T. via `-d sat` (most do; the scan falls
  back automatically if not)

## Safety

This tool only repairs filesystem *metadata* and mounts/unmounts drives. It
never formats, deletes, or runs destructive checks. For deep NTFS corruption
the correct fix is still `chkdsk /f` on Windows — see Troubleshooting.

## License

MIT — see [LICENSE](LICENSE).
