#!/usr/bin/bash
# Puts Halflight into its own subvolumes, for halflight-upgrade. Runs in a CachyOS container on
# the PC being upgraded, in two steps:
#   build.sh packages     the programs, chosen the way the USB installer chooses them
#   build.sh boot         language, services, and the start menu on the EFI partition
# Lines that start with "@@ " are shown to the person.
set -euo pipefail
exec 2>&1
[ -e /run/.containerenv ] || [ -e /.dockerenv ] || { echo "only for a container"; exit 1; }
: "${ROOT_UUID:?}" "${ESP_UUID:?}" "${SUBVOLUMES:?}"
src=/src; target=/target
. "$src/edition.conf"
options=noatime,compress=zstd:1
trap 'umount -R $target 2>/dev/null || true' EXIT
for part in $SUBVOLUMES; do
    mkdir -p "$target${part#*:}"
    mount -t btrfs -o "subvol=/${part%%:*},$options" "UUID=$ROOT_UUID" "$target${part#*:}"
done
retry() {
    local i
    for i in 1 2 3; do
        "$@" && return
        echo "Trying again ($i)"; sleep $((i * 20))
        # A server that was just being updated gives lists and signatures that don't match: ask
        # another one first, and get everything again.
        for list in {,$target}/etc/pacman.d/*mirrorlist; do
            [ -f "$list" ] || continue
            first="$(grep -m1 '^Server' "$list")" || continue
            { grep -vxF "$first" "$list"; echo "$first"; } > /tmp/list; cat /tmp/list > "$list"
        done
        rm -rf /var/lib/pacman/sync/* $target/var/lib/pacman/sync/* $target/var/cache/pacman/pkg/*
    done
    "$@"
}

calamares() {
    # The USB installer's choices: CachyOS's own lists with Halflight's changes.
    retry git clone -q --depth 1 https://github.com/CachyOS/cachyos-calamares /tmp/calamares
    root=/tmp/installer; mkdir -p $root/etc/calamares/modules $root/usr/share/calamares/branding/cachyos $root/usr/local/share/halflight
    install -D /tmp/calamares/src/modules/bootloader/main.py $root/usr/lib/calamares/modules/bootloader/main.py
    cp /tmp/calamares/settings_online.conf $root/etc/calamares/settings.conf
    find /tmp/calamares/src/modules \( -name '*.conf' -o -name netinstall.yaml \) -exec cp {} $root/etc/calamares/modules/ \;
    cp -r "$src/iso/branding" $root/usr/local/share/halflight/; touch $root/usr/local/share/halflight/{logo,welcome}.png
    python3 -I "$src/iso/halflight-installer" $root
}
choose() {   # choose base|desktop
    python3 -I - "$1" /tmp/installer/etc/calamares/modules <<'P'
import sys, yaml
what, folder = sys.argv[1:]
def names(g):
    for p in g.get("packages") or []:
        yield p if isinstance(p, str) else p["name"]
    for s in g.get("subgroups") or []:
        yield from names(s)
if what == "base":
    print(*yaml.safe_load(open(folder + "/pacstrap.conf"))["basePackages"])
else:
    for g in yaml.safe_load(open(folder + "/netinstall.yaml")):
        if g.get("selected") and "kernels" not in g["name"]:
            print(*names(g))
P
}

drivers() {
    arch-chroot $target pacman -Sy --noconfirm && arch-chroot $target chwd --autoconfigure || return
    # A graphics card it doesn't know gets the drivers that work without one.
    arch-chroot $target pacman -T vulkan-driver lib32-vulkan-driver ||
        arch-chroot $target pacman -S --noconfirm --needed vulkan-swrast lib32-vulkan-swrast
}

packages() {
    echo "@@ Getting ready"
    retry pacman -Sy --noconfirm --needed archlinux-keyring cachyos-keyring
    retry pacman -Su --noconfirm --needed arch-install-scripts btrfs-progs git python-yaml \
        cachyos-v3-mirrorlist cachyos-v4-mirrorlist
    # The lists as CachyOS ships them, with its own servers first. The volunteers' ones that
    # rate-mirrors would pick can be half way through an update.
    calamares
    # The fastest packages this processor can use, and Halflight's own.
    bash /tmp/calamares/src/scripts/detect-architecture /etc/pacman.conf
    printf '\n[%s]\nSigLevel = Optional TrustAll\nServer = %s\n' "$REPO_NAME" "$REPO_URL" >> /etc/pacman.conf

    ucode=amd-ucode; ! grep -q GenuineIntel /proc/cpuinfo || ucode=intel-ucode
    # The start-up image is made once, at the end, when everything it needs is there.
    mkdir -p $target/etc/pacman.d/hooks
    ln -s /dev/null $target/etc/pacman.d/hooks/90-mkinitcpio-install.hook
    echo "@@ Downloading and installing the base system"
    # One kernel: Afterglow is there to fall back on, and the EFI partition is small.
    base=$(choose base); desktop=$(choose desktop)
    retry pacstrap -K $target $base linux-cachyos linux-cachyos-headers "$ucode" \
        limine limine-entry-tool snapper btrfs-assistant limine-snapper-sync
    pacman -r $target -Scc --noconfirm >/dev/null || true; rm -rf $target/var/cache/pacman/pkg/*
    cp /etc/pacman.conf $target/etc/pacman.conf
    cp /etc/pacman.d/*mirrorlist* $target/etc/pacman.d/
    arch-chroot $target pacman-key --populate

    # Before the desktop, as the USB installer does: Steam needs a Vulkan driver, and pacman's own
    # first choice is a test version that clashes with the normal one.
    echo "@@ Installing the drivers for this PC"
    retry drivers
    rm -rf $target/var/cache/pacman/pkg/*

    echo "@@ Downloading and installing the desktop, Steam and the other apps (the longest part)"
    retry arch-chroot $target pacman -Syu --noconfirm --needed $desktop $EXTRA_PACKAGES
    rm -rf $target/var/cache/pacman/pkg/*
    # The start files belong on the EFI partition, which gets mounted here.
    find $target/boot -mindepth 1 -delete
    install -Dm755 /tmp/calamares/src/scripts/bootloader-post-setup $target/root/bootloader-post-setup
    arch-chroot $target systemd-machine-id-setup
    # Normally made at the first start. A power cut then leaves them empty, and remote sign-in never works again.
    if [ -x $target/usr/bin/ssh-keygen ]; then arch-chroot $target ssh-keygen -A; fi
    df -h $target
}

enable() { arch-chroot $target systemctl enable "$1" || echo "$1 isn't there."; }

boot() {
    echo "@@ Setting up language, services and accounts"
    pacman -Sy --noconfirm --needed arch-install-scripts btrfs-progs
    arch-chroot $target locale-gen
    echo '%wheel ALL=(ALL:ALL) ALL' > $target/etc/sudoers.d/10-installer; chmod 440 $target/etc/sudoers.d/10-installer
    for unit in NetworkManager cups avahi-daemon systemd-timesyncd bluetooth fstrim.timer ufw; do enable $unit; done
    [ ! -e $target/usr/bin/tailscaled ] || enable tailscaled
    arch-chroot $target systemctl enable plasmalogin.service || arch-chroot $target systemctl enable sddm.service
    arch-chroot $target systemctl set-default graphical.target
    if [ -e $target/etc/ufw/ufw.conf ]; then sed -i 's/^ENABLED=.*/ENABLED=yes/' $target/etc/ufw/ufw.conf; fi
    arch-chroot $target plymouth-set-default-theme halflight || true
    arch-chroot $target pwck -r || true

    echo "@@ Making the start menu"
    mount -t vfat -o umask=0077 "UUID=$ESP_UUID" $target/boot
    [ -e $target/boot/EFI/fedora/shimx64.efi ] || { echo "Afterglow's start file isn't on the EFI partition."; exit 1; }
    sed -i -E 's/^HOOKS=.*/HOOKS=(base systemd autodetect microcode modconf block keyboard sd-vconsole plymouth filesystems)/; s/^MODULES=\(\)/MODULES=(btrfs)/' \
        $target/etc/mkinitcpio.conf
    cp "$target/usr/share/wallpapers/HalflightDusk/contents/images/3840x2160.jpg" $target/boot/halflight.jpg
    cat > $target/boot/limine.conf <<CONF
timeout: 5
default_entry: 2

term_palette: 1c2229;e08080;7fb2d9;f3c078;7fb2d9;e6a95c;98c3e4;e6eaee
term_palette_bright: 4b5663;e08080;98c3e4;f3c078;98c3e4;f3c078;98c3e4;ffffff
term_background: ffffffff
term_foreground: e6eaee
term_background_bright: ffffffff
term_foreground_bright: ffffff
interface_branding:
wallpaper: boot():/halflight.jpg

/+$OS_NAME
    comment: machine-id=$(cat $target/etc/machine-id)

/Afterglow OS (before the upgrade)
    protocol: efi_chainload
    image_path: boot():/EFI/fedora/shimx64.efi
CONF
    # "last": the PC keeps starting Afterglow until Halflight has proved itself.
    cat > $target/etc/default/limine <<CONF
TARGET_OS_NAME="$OS_NAME"
ESP_PATH="/boot"
UEFI_BOOT_ORDER=last
FIND_BOOTLOADERS=no
KERNEL_CMDLINE[default]+="quiet nowatchdog splash rw rootflags=subvol=/@ root=UUID=$ROOT_UUID"
BOOT_ORDER="*, *lts, *fallback, Snapshots"
CONF
    rm -f $target/etc/pacman.d/hooks/90-mkinitcpio-install.hook
    mountpoint -q /sys/firmware/efi/efivars || mount -t efivarfs efivarfs /sys/firmware/efi/efivars
    arch-chroot $target limine-install
    # CachyOS's own last step: restore points in the menu, and the hook that adds new kernels.
    retry arch-chroot $target pacman -Sy
    arch-chroot $target bash -e /root/bootloader-post-setup
    rm -f $target/root/bootloader-post-setup; rm -rf $target/var/cache/pacman/pkg/*
    cat $target/boot/limine.conf
    grep -q 'protocol: linux' $target/boot/limine.conf || { echo "Halflight's kernel isn't in the start menu."; exit 1; }
    find $target/boot -type f -size +1M -exec ls -la {} +
    df -h $target $target/boot
}

"$1"
sync
