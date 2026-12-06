#!/usr/bin/bash
# Turn bootc-image-builder's installer ISO into the Afterglow OS installer:
#  - Anaconda gets the Afterglow sidebar, top bar, logo and violet highlights,
#    and shows the Afterglow release (e.g. 26.12) instead of Fedora's number;
#  - the boot menu says "Install Afterglow OS 26.12 (Amethyst)";
#  - the install is interactive: you choose the disk and create your account
#    (bootc-image-builder's default erases every disk without asking).
#
# The branding goes in images/updates.img, an overlay the installer's boot stage
# copies over its own files automatically, so install.img itself is untouched
# (no repacking, and its SELinux labels stay intact).
#
# Runs inside the OS image (make iso does this):  brand-iso.sh /output/bootiso/install.iso
set -euo pipefail
ISO="$1"
SRC="$(cd "$(dirname "$0")/.." && pwd)"
source "$SRC/build_files/os.conf"
source "$SRC/build_files/release.conf"

dnf5 -y -q install xorriso squashfs-tools mtools isomd5sum cpio >/dev/null

W="$(mktemp -d /var/tmp/brand-iso.XXXXXX)"
trap 'rm -rf "$W"' EXIT

echo "==> Reading the installer"
xorriso -osirrox on -indev "$ISO" \
    -extract /images/install.img "$W/install.img" \
    -extract /images/efiboot.img "$W/efiboot.img" \
    -extract /EFI/BOOT/grub.cfg "$W/grub.cfg" \
    -extract /osbuild.ks "$W/osbuild.ks" \
    -extract /osbuild-base.ks "$W/osbuild-base.ks" 2>/dev/null
chmod u+w "$W"/*
# Only the files we change (no xattrs needed: they're copied, not repacked).
unsquashfs -q -no-xattrs -d "$W/orig" "$W/install.img" \
    .buildstamp usr/share/anaconda/anaconda-gtk.css usr/share/anaconda/pixmaps >/dev/null
rm "$W/install.img"

echo "==> Building the Afterglow overlay"
O="$W/overlay"
mkdir -p "$O/usr/share/anaconda"
sed "s/^version = .*/version = ${RELEASE}/" "$W/orig/.buildstamp" > "$O/.buildstamp"
cat "$W/orig/usr/share/anaconda/anaconda-gtk.css" "$SRC/installer/afterglow.css" > "$O/usr/share/anaconda/anaconda-gtk.css"
cp -a "$W/orig/usr/share/anaconda/pixmaps" "$O/usr/share/anaconda/pixmaps"
P="$O/usr/share/anaconda/pixmaps"
# Sidebar logo with the release codename under "AFTERGLOW OS".
mkdir -p "$W/art"
cp "$SRC/installer/pixmaps/"*.png "$W/art/"
python3 "$SRC/build_files/brand-codename.py" "${CODENAME}" 11 "$W/art/sidebar-logo.png" >/dev/null
for dir in "$P" "$P"/*/; do
    for img in sidebar-bg.png sidebar-logo.png topbar-bg.png; do
        if [ -f "$dir/$img" ]; then cp "$W/art/$img" "$dir/$img"; fi
    done
done
cp "$SRC/installer/pixmaps/anaconda_header.png" "$P/anaconda_header.png"
# Our stylesheet goes last in every product stylesheet too, so it wins whichever one loads.
for css in "$P"/*.css "$P"/*/*.css; do
    if [ -f "$css" ]; then cat "$SRC/installer/afterglow.css" >> "$css"; fi
done
# Installer settings: disk, language, keyboard, time zone and account screens back on.
mkdir -p "$O/etc/anaconda/conf.d"
cp "$SRC/installer/anaconda.conf" "$O/etc/anaconda/conf.d/95-afterglow.conf"
(cd "$O" && find . | cpio -o -H newc -R 0:0 --quiet | gzip -9) > "$W/updates.img"

# Kickstart: bootc-image-builder pre-answers everything, including "erase all disks"
# (clearpart --all + autopart). Keep only the image to install and the network, and let
# the person installing choose the rest.
sed -i -E '/^(clearpart|autopart|reboot|lang|keyboard|timezone)( |$)/d' "$W/osbuild.ks" "$W/osbuild-base.ks"
# Updates: the installed system should follow the published image, not the local
# build the ISO was made from (localhost/...), which has no updates.
ref="$(python3 -c 'import json; print(json.load(open("/usr/share/afterglow/image-info.json")).get("image-ref", ""))' 2>/dev/null || true)"
if [ -n "$ref" ]; then
    sed -i -E "s#^(bootc switch --mutate-in-place --transport registry) .*#\1 ${ref}#" "$W/osbuild-base.ks"
    grep -q "registry ${ref}\$" "$W/osbuild-base.ks" || { echo "Couldn't set the update source in the kickstart" >&2; exit 1; }
fi
if grep -qE '^(clearpart|autopart|zerombr|ignoredisk)' "$W/osbuild.ks" "$W/osbuild-base.ks"; then
    echo "Refusing to continue: the kickstart still chooses disks" >&2; exit 1
fi

# Boot menu: both copies (ISO and the EFI boot partition used when booting from USB).
title="${OS_NAME} ${RELEASE} (${CODENAME})"
sed -i -e "s/${OS_NAME} [0-9][0-9]*/${title}/g" -e "s/Rescue a ${OS_NAME}/Rescue an ${OS_NAME}/g" "$W/grub.cfg"
mcopy -o -i "$W/efiboot.img" "$W/grub.cfg" ::EFI/BOOT/grub.cfg

echo "==> Writing the ISO"
# Same boot setup as the original (replay); padding inside the image keeps the
# small third GPT partition the original has.
xorriso -indev "$ISO" -outdev "$W/new.iso" -boot_image any replay -padding included \
    -map "$W/updates.img" /images/updates.img \
    -map "$W/grub.cfg" /EFI/BOOT/grub.cfg \
    -map "$W/osbuild.ks" /osbuild.ks \
    -map "$W/osbuild-base.ks" /osbuild-base.ks \
    -map "$W/efiboot.img" /images/efiboot.img \
    -append_partition 2 0xef "$W/efiboot.img" 2>&1 | grep -E "^xorriso : (FAILURE|SORRY)" || true
test -s "$W/new.iso"
# xorriso leaves a few zero sectors after the backup GPT; trim them so the backup GPT
# sits at the very end of the image, as it does in the original.
python3 - "$W/new.iso" <<'PY'
import os, sys
p = sys.argv[1]
with open(p, "rb") as f:
    f.seek(512); hdr = f.read(92)
    alt = int.from_bytes(hdr[32:40], "little")
    f.seek(alt * 512); assert f.read(8) == b"EFI PART", "no backup GPT where expected"
    f.seek((alt + 1) * 512); tail = f.read()
if tail and tail.count(0) == len(tail):
    os.truncate(p, (alt + 1) * 512)
PY
implantisomd5 --force "$W/new.iso" >/dev/null
mv "$W/new.iso" "$ISO"
echo "==> Done: $ISO is the ${title} installer"
