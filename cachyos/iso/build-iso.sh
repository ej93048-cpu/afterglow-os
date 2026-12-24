#!/usr/bin/bash
# Build the Halflight installer image: CachyOS's own live image, set up to install
# Halflight. Run as root on CachyOS (GitHub Actions does):
#   build-iso.sh OUT
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
. "$here/../../build_files/release.conf"
. "$here/../edition.conf"             # after the other: its name for the release wins
work="${WORK:-$(mktemp -d)}"; chmod 755 "$work"      # pacman reads our repository there as another user
git clone --depth 1 https://github.com/CachyOS/CachyOS-Live-ISO "$work/live"
cd "$work/live"
root=archiso/airootfs

# Edit a file, and stop if it no longer contains what is being replaced.
swap() { grep -qF -- "$2" "$1" || { echo "build-iso: $1 has changed: $2"; exit 1; }; python3 -I - "$@" <<'P'
import sys
path, old, new = sys.argv[1:4]
text = open(path).read()
open(path, "w").write(text.replace(old, new))
P
}

install -Dm755 "$here/halflight-installer" "$root/usr/local/bin/halflight-installer"
swap archiso/profiledef.sh '["/usr/local/bin/calamares-online.sh"]="0:0:755"' \
    $'["/usr/local/bin/calamares-online.sh"]="0:0:755"\n  ["/usr/local/bin/halflight-installer"]="0:0:755"'
swap "$root/usr/local/bin/calamares-online.sh" '    exec pkexec-wrapper calamares' \
    $'    sudo /usr/local/bin/halflight-installer || exit 1\n    exec pkexec-wrapper calamares'
# The installed system updates from Halflight's repository on GitHub too.
printf '\n[%s]\nSigLevel = Optional TrustAll\nServer = %s\n' "$REPO_NAME" "$REPO_URL" >> "$root/etc/pacman-more.conf"
for p in python-yaml kdialog libnotify qt6-tools; do
    grep -qx "$p" archiso/packages_desktop.x86_64 || echo "$p" >> archiso/packages_desktop.x86_64
done
# GitHub takes files up to 2 GiB. The packages of the installed system are downloaded while
# installing, so the image can do without: rescue tools, the second kernel, a compiler,
# and NVIDIA's driver (the open one shows the installer; the installed PC gets NVIDIA's).
for p in cachyos-hello clonezilla cloud-init darkhttpd fakeroot firefox gcc hyperv irssi kate kcalc \
         linux-cachyos-lts linux-cachyos-lts-nvidia-open linux-cachyos-lts-zfs linux-cachyos-nvidia-open \
         lynx mc nmap nvidia-utils occt open-vm-tools opendesktop-fonts partimage partitionmanager paru refind spectacle \
         tcpdump vim virtualbox-guest-utils wvdial; do
    sed -i "/^$p\$/d" archiso/packages_desktop.x86_64
done
swap archiso/pacman.conf 'HoldPkg     = pacman glibc' \
    $'HoldPkg     = pacman glibc\nNoExtract   = usr/share/wallpapers/* !usr/share/wallpapers/Next/*'
# The installer and the partition library it was built for.
"$here/match-kpmcore.sh" "$work/matched"
if [ -e "$work/matched/matched.db" ]; then
    # Ahead of the other repositories, so this version is the one that gets installed.
    python3 -I - archiso/pacman.conf "$work/matched" <<'P'
import re, sys
text = open(sys.argv[1]).read()
new, n = re.subn(r"(?m)^\[(?!options\])", f"[matched]\nSigLevel = Optional TrustAll\nServer = file://{sys.argv[2]}\n\n[", text, count=1)
if n != 1:
    sys.exit("build-iso: no repositories in pacman.conf")
open(sys.argv[1], "w").write(new)
P
fi
"$here/match-boost.sh" "$root/usr/lib"
# Keep that tested pair: CachyOS's script would fetch a newer installer each time.
swap "$root/usr/local/bin/calamares-online.sh" '    sudo pacman -Sy --noconfirm cachyos-calamares cachyos-installer-libs' \
    '    # Halflight keeps the installer this image was tested with.'
# One kernel: its own preset makes the start-up image, and every boot entry uses it.
rm archiso/airootfs/etc/mkinitcpio.d/linux.preset
python3 -I - archiso/grub/grub.cfg <<'P'
import re, sys
text = open(sys.argv[1]).read()
text, n = re.subn(r'(?ms)^menuentry "CachyOS LTS Kernel".*?^}\n\n?', "", text)
text, m = re.subn(r'(?ms)^menuentry "(Welcome to|-----).*?^}\n', "", text)
if (n, m) != (1, 2):
    sys.exit("build-iso: the boot menu has changed")
text = text.replace('"CachyOS LTS Kernel (CLI)"', '"CachyOS, text only"')
text = text.replace('"CachyOS Legacy Hardware (GPU nomodeset)"', '"CachyOS, basic graphics (if the screen stays black)"')
open(sys.argv[1], "w").write(text)
P
sed -i 's/linux-cachyos-lts/linux-cachyos/g' archiso/grub/*.cfg archiso/syslinux/*.cfg archiso/efiboot/loader/entries/*.conf

# The look: installer, live desktop and boot menu
overlay="$here/../overlay/usr/share"; art="$root/usr/local/share/halflight"
mkdir -p "$art"; cp -r "$here/branding" "$art/branding"
sed -i "s/@RELEASE@/$RELEASE/g" "$art/branding/branding.desc"
rsvg-convert -w 256 "$overlay/icons/hicolor/scalable/apps/afterglow-logo.svg" -o "$art/logo.png"
cp "$overlay/wallpapers/HalflightDusk/contents/images/3840x2160.jpg" "$art/wallpaper.jpg"
fonts="$here/../../system_files/usr/share/fonts/geist"
python3 -I "$here/make-art.py" "$art/wallpaper.jpg" "$art/logo.png" "$fonts/Geist-SemiBold.ttf" "$art"
mkdir -p "$root/usr/share/fonts" "$root/usr/share/color-schemes"
cp -r "$fonts" "$root/usr/share/fonts/geist"
cp "$overlay/color-schemes/HalflightDusk.colors" "$root/usr/share/color-schemes/"
install -Dm755 "$here/live/halflight-live" "$root/usr/local/bin/halflight-live"
install -Dm644 "$here/live/halflight-live.desktop" "$root/etc/xdg/autostart/halflight-live.desktop"
install -Dm644 "$here/live/halflight-install.desktop" "$root/usr/share/applications/halflight-install.desktop"
# The live desktop starts with our picture instead of switching to it.
cat > "$root/etc/pacman.d/hooks/91-halflight-wallpaper.hook" <<'H'
# remove from airootfs!
[Trigger]
Operation = Install
Type = Path
Target = usr/share/wallpapers/Next/*

[Action]
Description = Using the Halflight wallpaper...
When = PostTransaction
Exec = /usr/bin/find /usr/share/wallpapers/Next/contents -type f -path "*images*" -exec cp -f /usr/local/share/halflight/wallpaper.jpg {} ;
H
cp "$here/live/layout.js" "$overlay/icons/hicolor/scalable/apps/afterglow-mark.svg" "$art/"; mv "$art/afterglow-mark.svg" "$art/mark.svg"
cat > "$root/etc/pacman.d/hooks/92-halflight-taskbar.hook" <<'H'
# remove from airootfs!
[Trigger]
Operation = Install
Type = Path
Target = usr/share/plasma/look-and-feel/org.cachyos.desktop/contents/layouts/org.kde.plasma.desktop-layout.js

[Action]
Description = Using the Halflight taskbar...
When = PostTransaction
Exec = /usr/bin/cp -f /usr/local/share/halflight/layout.js /usr/share/plasma/look-and-feel/org.cachyos.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
H
# The screen stays on while it installs.
mkdir -p "$root/etc/skel/.config" "$root/etc/skel/Desktop"
printf '[AC][Display]\nDimDisplayWhenIdle=false\nDimDisplayIdleTimeoutSec=-1\nTurnOffDisplayWhenIdle=false\nTurnOffDisplayIdleTimeoutSec=-1\n\n[AC][SuspendAndShutdown]\nAutoSuspendAction=0\n' > "$root/etc/skel/.config/powerdevilrc"
printf '[Daemon]\nAutolock=false\nLockOnResume=false\n' > "$root/etc/skel/.config/kscreenlockerrc"
install -Dm755 "$here/live/halflight-install.desktop" "$root/etc/skel/Desktop/halflight-install.desktop"
swap archiso/profiledef.sh '["/usr/local/bin/halflight-installer"]="0:0:755"' \
    $'["/usr/local/bin/halflight-installer"]="0:0:755"\n  ["/usr/local/bin/halflight-live"]="0:0:755"\n  ["/etc/skel/Desktop/halflight-install.desktop"]="0:0:755"'

title="Halflight OS $RELEASE ($CODENAME)"
sed -i -E "s/^menuentry \"CachyOS/menuentry \"Install $title/" archiso/grub/*.cfg
sed -i "s/CachyOS/Halflight OS/g" archiso/grub/*.cfg archiso/syslinux/*.cfg
sed -i 's/^iso_application=.*/iso_application="Halflight OS installer"/' archiso/profiledef.sh

# One date for the whole build: the file is named after it, also when midnight passes.
SOURCE_DATE_EPOCH="$(date +%s)" USER=root ./buildiso.sh -p desktop -w
mv out/desktop/*.iso "$out/halflight-$RELEASE.iso"
size=$(stat -c %s "$out/halflight-$RELEASE.iso")
[ "$size" -lt $((2 << 30)) ] || echo "::warning::The image is $((size >> 20)) MiB, too big for a GitHub release (2048 MiB)."
(cd "$out" && sha256sum "halflight-$RELEASE.iso" > "halflight-$RELEASE.iso.sha256")
ls -la "$out"
