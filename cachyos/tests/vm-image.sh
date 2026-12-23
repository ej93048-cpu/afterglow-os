#!/usr/bin/bash
# Installs Halflight onto a disk image for desktop-test.sh: vm-image.sh REPO OUT
# Runs in a privileged CachyOS container (GitHub Actions).
set -euxo pipefail
[ -e /.dockerenv ] || { echo "only for a container"; exit 1; }
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(realpath "$1")"; out="$(mkdir -p "$2" && realpath "$2")"
pacman -Syu --noconfirm --needed arch-install-scripts btrfs-progs git python-yaml
printf '\n[halflight]\nSigLevel = Optional TrustAll\nServer = file:///srv/repo\n' >> /etc/pacman.conf
mkdir -p /srv; cp -r "$repo" /srv/repo

# The same packages the installer picks, minus the kernels and boot loader.
git clone -q --depth 1 https://github.com/CachyOS/cachyos-calamares /tmp/calamares
root=/tmp/installer; mkdir -p $root/etc/calamares/modules $root/usr/share/calamares/branding/cachyos $root/usr/local/share/halflight
install -D /tmp/calamares/src/modules/bootloader/main.py $root/usr/lib/calamares/modules/bootloader/main.py
cp /tmp/calamares/settings_online.conf $root/etc/calamares/settings.conf
find /tmp/calamares/src/modules \( -name '*.conf' -o -name netinstall.yaml \) -exec cp {} $root/etc/calamares/modules/ \;
cp -r "$here/../iso/branding" $root/usr/local/share/halflight/; touch $root/usr/local/share/halflight/{logo,welcome}.png
python3 -I "$here/../iso/halflight-installer" $root
packages=$(python3 - $root/etc/calamares/modules/netinstall.yaml <<'P'
import sys, yaml
def names(g):
    for p in g.get("packages") or []:
        yield p if isinstance(p, str) else p["name"]
    for s in g.get("subgroups") or []:
        yield from names(s)
for g in yaml.safe_load(open(sys.argv[1])):
    if g.get("selected") and "kernels" not in g["name"]:
        print(*names(g))
P
)

truncate -s 24G "$out/disk.img"; mkfs.btrfs -q "$out/disk.img"
mount -o loop "$out/disk.img" /mnt; btrfs subvolume create /mnt/@; umount /mnt
mount -o loop,subvol=@,compress=zstd:1 "$out/disk.img" /mnt
mkdir -p /mnt/etc /mnt/srv; cp -r "$repo" /mnt/srv/repo
printf 'MODULES=(virtio_pci virtio_blk virtio_gpu btrfs)\nHOOKS=(base udev plymouth modconf block filesystems)\n' > /tmp/vm.conf
install -Dm644 /tmp/vm.conf /mnt/etc/mkinitcpio.conf.d/vm.conf
pacstrap -c /mnt base linux-cachyos sudo snapper mesa vulkan-swrast $packages
cp /etc/pacman.conf /mnt/etc/pacman.conf; cp /etc/pacman.d/*mirrorlist* /mnt/etc/pacman.d/
echo 'UUID='"$(blkid -s UUID -o value "$out/disk.img")"' / btrfs subvol=@,compress=zstd:1 0 0' > /mnt/etc/fstab
echo halflight > /mnt/etc/hostname; echo LANG=C.UTF-8 > /mnt/etc/locale.conf
install -Dm755 "$here/vm-session.sh" /mnt/usr/local/bin/vm-session
install -Dm755 "$here/vm-sign-in.sh" /mnt/usr/local/bin/vm-sign-in
install -Dm644 -t /mnt/usr/local/share/covers "$here"/covers/*.jpg
arch-chroot /mnt bash -eux <<'S'
useradd -m -G wheel,uucp -c Sam player; useradd -m -c Maya maya
printf "player:dusk\nmaya:dusk\n" | chpasswd
echo '%wheel ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/vm
snapper --no-dbus -c root create-config /
systemctl enable NetworkManager
systemctl enable plasmalogin.service || systemctl enable sddm.service
printf '[Unit]\nAfter=display-manager.service\n[Service]\nExecStart=/usr/local/bin/vm-sign-in\n[Install]\nWantedBy=graphical.target\n' > /etc/systemd/system/vm-sign-in.service
systemctl enable vm-sign-in.service
printf '[Desktop Entry]\nType=Application\nName=Test\nExec=/usr/local/bin/vm-session\n' > /etc/xdg/autostart/vm-session.desktop
S
# The same step the installer ends with.
arch-chroot /mnt /usr/libexec/afterglow-flatpak-setup
cp /mnt/boot/vmlinuz-linux-cachyos "$out/kernel"; cp /mnt/boot/initramfs-linux-cachyos.img "$out/initrd"
umount /mnt; chmod a+rw "$out"/*
