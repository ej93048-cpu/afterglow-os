#!/usr/bin/bash
# Runs inside the container build. Installs the gaming stack and applies branding.
set -euxo pipefail

source /ctx/os.conf
source /ctx/release.conf          # RELEASE (e.g. 26.12) and CODENAME (e.g. Amethyst)
FEDORA="$(rpm -E %fedora)"
BUILD_ID="$(date -u +%Y%m%d.%H%M)"

### 0. KDE Frameworks in step #################################################
# The base image can lag a KDE Frameworks update that Fedora has already shipped. A later
# install (Steam did this in December 2026) then pulls in some of the new frameworks
# (kf6-kio 6.33) but not the rest (kf6-kcoreaddons stays 6.32): their library names
# match, so dnf sees nothing missing, and Dolphin and every other KIO app fails to start
# with "undefined symbol". Bring all of them up to the same version first.
dnf5 upgrade -y 'kf6-*'

### 1. Gaming stack from Fedora ##############################################
dnf5 install -y \
    gamescope \
    gamemode \
    mangohud \
    vkBasalt \
    goverlay \
    lutris \
    vulkan-tools \
    mesa-vulkan-drivers \
    mesa-vulkan-drivers.i686 \
    mesa-dri-drivers.i686

### 2. Steam ##################################################################
# Comes from negativo17's fedora-multimedia repo, which the base image already has.
dnf5 install -y steam steam-devices

### 3. Services ##############################################################
# Flathub apps and the update source run from timers shortly after boot (and then daily /
# hourly), not as boot services: neither holds up boot waiting for network-online.
# Installed PCs lose the old multi-user.target links with their next update.
systemctl enable afterglow-flatpak-setup.timer
# Afterglow Updates: PyQt6 runs its window; the user timer does the background checks.
dnf5 install -y python3-pyqt6
systemctl --global enable afterglow-updates-check.timer afterglow-notify-sound.service

# Which published image this edition updates from (read by afterglow-update-source
# and Afterglow Updates).
mkdir -p /usr/share/afterglow
cat > /usr/share/afterglow/image-info.json <<INFO
{"name": "${OS_NAME}", "edition": "${VARIANT:-main}", "release": "${RELEASE}", "codename": "${CODENAME}", "image-ref": "${IMAGE_REF:-}"}
INFO

### 4. Branding ##############################################################
# Keep ID=fedora and VERSION_ID (Fedora's number): dnf and other tools rely on them.
# Everything people see says Afterglow OS <release> (<codename>).
sed -i \
    -e "s/^NAME=.*/NAME=\"${OS_NAME}\"/" \
    -e "s/^VERSION=.*/VERSION=\"${RELEASE} (${CODENAME})\"/" \
    -e "s/^VERSION_CODENAME=.*/VERSION_CODENAME=${CODENAME,,}/" \
    -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"${OS_NAME} ${RELEASE} (${CODENAME})\"/" \
    -e "s/^VARIANT=.*/VARIANT=\"${CODENAME} · Fedora ${FEDORA}\"/" \
    -e "s/^VARIANT_ID=.*/VARIANT_ID=${OS_ID}/" \
    -e "s/^DEFAULT_HOSTNAME=.*/DEFAULT_HOSTNAME=\"${OS_ID}\"/" \
    -e "s/^ANSI_COLOR=.*/ANSI_COLOR=\"0;38;2;139;92;246\"/" \
    -e "s|^HOME_URL=.*|HOME_URL=\"${OS_HOME_URL}\"|" \
    -e "s|^BUG_REPORT_URL=.*|BUG_REPORT_URL=\"${OS_HOME_URL}/issues\"|" \
    /usr/lib/os-release
grep -q '^VARIANT_ID=' /usr/lib/os-release || echo "VARIANT_ID=${OS_ID}" >> /usr/lib/os-release
printf 'IMAGE_VERSION="%s"\nBUILD_ID="%s"\n' "${RELEASE}" "${BUILD_ID}" >> /usr/lib/os-release
sed -i "s|^LOGO=.*|LOGO=afterglow-logo|" /usr/lib/os-release
grep -q '^LOGO=' /usr/lib/os-release || echo "LOGO=afterglow-logo" >> /usr/lib/os-release

### 4b. Brave is the browser ################################################
# Brave comes from Flathub on first boot (flatpaks.list); Firefox goes, and every
# "open a web page" default points at Brave.
dnf5 remove -y firefox firefox-langpacks
# KDE's Welcome Center would open on top of Afterglow Welcome (and again after Plasma
# upgrades); Afterglow Welcome replaces it.
dnf5 remove -y plasma-welcome
for f in /usr/share/applications/mimeapps.list /usr/share/kde-settings/kde-profile/default/xdg/kde-mimeapps.list; do
    test -f "$f" || continue; sed -i 's/org\.mozilla\.firefox\.desktop/com.brave.Browser.desktop/g' "$f"
done

### 4c. Login screen ########################################################
# SDDM with the Afterglow theme (/usr/share/sddm/themes/afterglow) instead of KDE's
# Plasma Login Manager, whose layout can't be themed. Installed PCs switch over with
# their next update: the display-manager link in /etc follows the image unless changed.
dnf5 remove -y plasma-login-manager kcm-plasmalogin kde-settings-plasmalogin
dnf5 install -y sddm sddm-wayland-plasma sddm-kcm
rm -f /etc/systemd/system/display-manager.service
systemctl enable sddm.service

### 5. Desktop theme #########################################################
# Colours, wallpaper, logo and the "Afterglow Neon" global theme come from system_files/.
dnf5 install -y papirus-icon-theme rsms-inter-fonts jetbrains-mono-fonts-all
# Geist, the interface font, ships in system_files/usr/share/fonts/geist (OFL, from Vercel's
# geist 1.10.0 package); Inter stays for the sign-in screen.
fc-cache -f /usr/share/fonts/geist

# Violet folders: point Papirus's folder icons at its violet set (what papirus-folders does).
for theme in /usr/share/icons/Papirus /usr/share/icons/Papirus-Dark /usr/share/icons/Papirus-Light; do
    find "$theme" -path '*/places/*' -type l -lname '*folder-blue*' | while read -r link; do
        target="$(readlink "$link")"
        violet="${target//folder-blue/folder-violet}"
        if [ -e "$(dirname "$link")/$violet" ]; then ln -sfn "$violet" "$link"; fi
    done
done

# Afterglow cursor: Breeze's crisp shapes with the loading spinner in Afterglow violet and
# magenta instead of teal and pink. Bitmap (X11) cursors stay Breeze's.
cp -a /usr/share/icons/breeze_cursors /usr/share/icons/Afterglow
find /usr/share/icons/Afterglow/cursors_scalable -name '*.svg' -exec \
    sed -i -e 's/#46a7ac/#8b5cf6/g' -e 's/#d4497f/#d946ef/g' -e 's/#3daee9/#8b5cf6/g' {} +
sed -i -e 's/^Name=.*/Name=Afterglow/' -e '/^Name\[/d' -e '/^Comment\[/d' \
    -e 's/^Comment=.*/Comment=Afterglow OS cursors (based on Breeze by the KDE VDG)/' /usr/share/icons/Afterglow/index.theme
printf '[Icon Theme]\nInherits=Afterglow\n' > /usr/share/icons/default/index.theme

# Boot splash (shown when kargs include rhgb/splash: see /usr/lib/bootc/kargs.d).
for f in entry.png bullet.png lock.png capslock.png keyboard.png keymap-render.png; do
    if [ -f "/usr/share/plymouth/themes/spinner/$f" ]; then cp "/usr/share/plymouth/themes/spinner/$f" /usr/share/plymouth/themes/afterglow/; fi
done
plymouth-set-default-theme afterglow

# Fedora's own KDE default profile also names a theme; point it at Afterglow OS too, so
# anything that reads Fedora's profile instead of /etc/xdg still gets Afterglow OS.
sed -i 's/^LookAndFeelPackage=.*/LookAndFeelPackage=org.afterglow.desktop/' \
    /usr/share/kde-settings/kde-profile/default/xdg/kdeglobals
chmod 0755 /usr/libexec/afterglow-first-login /usr/libexec/afterglow-wake

# Login screen wallpaper: /usr/lib/plasmalogin/plasmalogin.conf.d/50-afterglow.conf

gtk-update-icon-cache -f /usr/share/icons/hicolor || true

### 5b. Feature drop-ins #####################################################
# Each feature that needs build steps (packages, settings) has its own script in
# build_files/build.d/, run here in name order (e.g. 20-glow.sh, 30-ember.sh). Keeps
# features independent of each other and of this file. Same environment as this script.
for part in /ctx/build.d/*.sh; do
    if [ -f "$part" ]; then echo "==> build.d: ${part##*/}"; source "$part"; fi
done

### 6. NVIDIA (only for the NVIDIA build) ####################################
# Universal Blue's prebuilt open kernel driver + their install script, the same way
# their own -nvidia images do it. Needed for RTX 20-series and newer (incl. RTX 50).
if [ "${VARIANT:-main}" = "nvidia" ]; then
    KVER="$(rpm -q --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}' kernel)"
    grep -q "KERNEL_VERSION=${KVER}" /nvidia-rpms/kmods/nvidia-vars || {
        echo "NVIDIA driver was built for a different kernel than ${KVER}:"; cat /nvidia-rpms/kmods/nvidia-vars; exit 1; }
    mkdir -p /tmp/akmods-rpms && cp -r /nvidia-rpms/. /tmp/akmods-rpms/
    chmod +x /tmp/akmods-rpms/ublue-os/nvidia-install.sh
    IMAGE_NAME=kinoite AKMODNV_PATH=/tmp/akmods-rpms /tmp/akmods-rpms/ublue-os/nvidia-install.sh
    sed -i "s/^VARIANT=\"\(.*\)\"/VARIANT=\"\1 · NVIDIA\"/" /usr/lib/os-release
fi

### 6b. About This System ####################################################
# Fedora's kde-settings points the About page at the Fedora logo. Show the Afterglow logo,
# the Afterglow version (not Fedora's 45), the edition and the credit line instead.
OS_VARIANT="$(. /usr/lib/os-release && echo "$VARIANT")"   # e.g. Amethyst · Fedora 45 · NVIDIA
cat > /etc/xdg/kcm-about-distrorc <<ABOUT
[General]
LogoPath=/usr/share/icons/hicolor/scalable/apps/afterglow-logo.svg
Website=${OS_HOME_URL}
UseOSReleaseVersion=true
Variant=${OS_VARIANT#"${CODENAME} · "} · ${OS_CREDIT}
ABOUT

### 7. Early-boot image ######################################################
# Rebuilt so it carries the Afterglow boot splash (and, on NVIDIA, the driver: without it
# NVIDIA desktops boot to black).
KVER="$(rpm -q --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}' kernel)"
dracut --no-hostonly --kver "${KVER}" --reproducible --zstd -v --add "ostree plymouth" \
    -f "/usr/lib/modules/${KVER}/initramfs.img"
chmod 0600 "/usr/lib/modules/${KVER}/initramfs.img"

### 8. Clean up ##############################################################
dnf5 clean all
rm -rf /var/log/dnf5.log* /var/lib/dnf
