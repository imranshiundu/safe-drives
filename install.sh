#!/usr/bin/env bash
#
# install.sh — deploy safe-drives to this machine.
#
# Must be run as root (e.g. `sudo ./install.sh`). It copies the scripts and
# config into system locations, reloads udev/systemd, enables the health
# timer, and removes the predecessor per-drive setup if present.
#
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DEST=/usr/local/sbin

echo "==> installing scripts to $DEST"
for s in safe-mount.sh safe-eject.sh eject-all.sh drive-health.sh ntfs-clean.sh; do
    install -m 0755 "$SRC/src/$s" "$DEST/$s"
done

echo "==> installing udev rule"
install -m 0644 "$SRC/src/udev/99-safe-drives.rules" /etc/udev/rules.d/99-safe-drives.rules

echo "==> installing systemd units"
install -m 0644 "$SRC/src/systemd/safe-drive-automount.service" /etc/systemd/system/
install -m 0644 "$SRC/src/systemd/drive-health.service"         /etc/systemd/system/
install -m 0644 "$SRC/src/systemd/drive-health.timer"           /etc/systemd/system/

echo "==> installing sudoers (0440)"
install -m 0440 "$SRC/src/sudoers.d/safe-drives" /etc/sudoers.d/safe-drives
visudo -c -f /etc/sudoers.d/safe-drives >/dev/null

echo "==> installing polkit rule"
install -m 0644 "$SRC/src/polkit/50-safe-drives.rules" /etc/polkit-1/rules.d/50-safe-drives.rules

echo "==> installing shell aliases to /etc/profile.d"
install -m 0644 "$SRC/src/shell/aliases.sh" /etc/profile.d/safe-drives-aliases.sh

echo "==> removing predecessor per-drive setup (if any)"
systemctl disable --now ntfs-health.timer >/dev/null 2>&1 || true
systemctl disable ntfs-automount@.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/ntfs-automount@.service \
      /etc/systemd/system/ntfs-health.service \
      /etc/systemd/system/ntfs-health.timer \
      /etc/udev/rules.d/99-ntfs-automount.rules \
      /etc/sudoers.d/eject500
rm -f /usr/local/sbin/ntfs-safe-mount.sh /usr/local/sbin/ntfs-safe-eject.sh /usr/local/sbin/ntfs-health.sh

echo "==> preparing mount root"
mkdir -p /mnt/auto

echo "==> reloading udev + systemd"
udevadm control --reload-rules
systemctl daemon-reload
systemctl enable drive-health.timer >/dev/null

echo
echo "safe-drives installed."
echo "Open a new shell (or 'source /etc/profile.d/safe-drives-aliases.sh') to get the aliases:"
echo "  mount-drive, eject, eject-all, health"
echo "Note: if migrating from the old per-drive fstab entry, remove the"
echo "UUID=... /mnt/500GB line from /etc/fstab to avoid a double mount."
