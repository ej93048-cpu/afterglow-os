#!/usr/bin/bash
# Build the Halflight installer image: CachyOS's own live image, set up to install
# Halflight. Run as root on CachyOS (GitHub Actions does):
#   build-iso.sh OUT
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
. "$here/../edition.conf"
. "$here/../../build_files/release.conf"
work="${WORK:-$(mktemp -d)}"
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
grep -qx python-yaml archiso/packages_desktop.x86_64 || echo python-yaml >> archiso/packages_desktop.x86_64
# Smaller image: none of the rescue extras an installer doesn't need.
sed -i -E '/^(cachyos-hello|clonezilla|cloud-init|firefox|hyperv|kate|occt|open-vm-tools|spectacle|virtualbox-guest-utils)$/d' archiso/packages_desktop.x86_64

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
swap archiso/profiledef.sh '["/usr/local/bin/halflight-installer"]="0:0:755"' \
    $'["/usr/local/bin/halflight-installer"]="0:0:755"\n  ["/usr/local/bin/halflight-live"]="0:0:755"'

title="Halflight OS $RELEASE ($CODENAME)"
sed -i -E "s/^menuentry \"CachyOS/menuentry \"Install $title/" archiso/grub/*.cfg
sed -i "s/CachyOS/Halflight OS/g" archiso/grub/*.cfg archiso/syslinux/*.cfg
sed -i 's/^iso_application=.*/iso_application="Halflight OS installer"/' archiso/profiledef.sh

./buildiso.sh -p desktop -w
mv out/desktop/*.iso "$out/halflight-$RELEASE.iso"
(cd "$out" && sha256sum "halflight-$RELEASE.iso" > "halflight-$RELEASE.iso.sha256")
ls -la "$out"
