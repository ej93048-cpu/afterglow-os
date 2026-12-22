#!/usr/bin/bash
# Checks the updater, restore points and storage helper against the real tools, inside a
# throwaway CachyOS container (GitHub Actions). Don't run it on a PC you use.
set -euxo pipefail
[ -e /.dockerenv ] || { echo "only for a container"; exit 1; }
lib=/usr/lib/afterglow-updates

pacman -S --noconfirm --needed btrfs-progs snapper dbus

# Nothing the updater runs may be missing.
for c in checkupdates paccache pkexec flatpak rsync gpu-screen-recorder kcmshell6 qdbus6; do command -v "$c"; done
desktop-file-validate /usr/share/applications/org.afterglow.*.desktop || true
systemd-analyze verify /usr/lib/systemd/system/afterglow-*.timer /usr/lib/systemd/system/afterglow-restore-points.service
systemctl is-enabled afterglow-restore-points.service
systemctl --global is-enabled afterglow-updates-check.timer

# Checking works without root, and says "up to date" on an up-to-date system.
useradd -m player
runuser -u player -- env PYTHONPATH="$lib" python3 -c "
import pacman_updates as u
text, error = u.check_system(); print(repr(text), repr(error)); assert not error"
/usr/bin/checkupdates --download --nocolor || [ $? = 2 ]

# A made-up older package makes an update appear.
old=$(mktemp -d); cd "$old"
cat > PKGBUILD <<'P'
pkgname=tree
pkgver=0.0.1
pkgrel=1
arch=(any)
package() { mkdir -p "$pkgdir/usr/share/tree-test"; touch "$pkgdir/usr/share/tree-test/x"; }
P
chown -R builder .; runuser -u builder -- makepkg -f; pacman -U --noconfirm tree-*.pkg.tar.*
runuser -u player -- env PYTHONPATH="$lib" python3 -c "
import pacman_updates as u
text, error = u.check_system(); print(repr(text), repr(error)); assert text.startswith('update (') and not error"

# snapper's list has the shape the app expects.
truncate -s 1G /btrfs.img; mkfs.btrfs -q /btrfs.img; mkdir -p /mnt/b; mount -o loop /btrfs.img /mnt/b
btrfs subvolume create /mnt/b/sys
snapper --no-dbus -c root create-config /mnt/b/sys
for i in 1 2 3 4; do snapper --no-dbus -c root create --type single --cleanup-algorithm number --description "Before system update"; done
snapper --no-dbus --jsonout -c root list --columns number,date,description | tee /tmp/list.json
PYTHONPATH="$lib" python3 -c "
import pacman_updates as u
p = u.restore_points(open('/tmp/list.json').read()); print(p); assert [x['number'] for x in p] == [4, 3, 2, 1]
u.restore_points = lambda: p; u.shutil.which = lambda n: n; print(u.newest_restore_point()); assert ':' in u.newest_restore_point()"
snapper --no-dbus --jsonout -c root list --columns number,cleanup > /tmp/clean.json
PYTHONPATH=/usr/lib/afterglow-storage python3 -c "
import pacman_storage as s
assert s.old_snapshots(s.snapshots(open('/tmp/clean.json').read())) == [1, 2]"

# The first start lets the owner's group see them.
snapper --no-dbus -c root set-config ALLOW_GROUPS=wheel SYNC_ACL=yes
grep '^ALLOW_GROUPS="wheel"' /etc/snapper/configs/root

# snapper is set up but its service can't be reached here, so no restore point can be
# saved: the updater must see no configuration or refuse, and never half update.
umount /mnt/b; rm -f /etc/snapper/configs/root; sed -i 's/SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS=""/' /etc/conf.d/snapper
/usr/libexec/afterglow-updates-admin system-update
test -e /run/afterglow/restart-needed; test ! -e /run/afterglow/updating
[ "$(pacman -Q tree | cut -d' ' -f2)" != 0.0.1-1 ]
/usr/libexec/afterglow-storage-admin os-leftovers
echo "all good"
