#!/usr/bin/bash
# Runs inside the container build. Installs the gaming stack and applies branding.
set -euxo pipefail

source /ctx/os.conf
source /ctx/release.conf          # RELEASE (e.g. 26.12) and CODENAME (e.g. Amethyst)
FEDORA="$(rpm -E %fedora)"
BUILD_ID="$(date -u +%Y%m%d.%H%M)"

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
systemctl enable afterglow-flatpak-setup.service
systemctl enable afterglow-update-source.service
# Afterglow Updates: PyQt6 runs its window; the user timer does the background checks.
dnf5 install -y python3-pyqt6
systemctl --global enable afterglow-updates-check.timer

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
    /usr/lib/os-release
grep -q '^VARIANT_ID=' /usr/lib/os-release || echo "VARIANT_ID=${OS_ID}" >> /usr/lib/os-release
printf 'IMAGE_VERSION="%s"\nBUILD_ID="%s"\n' "${RELEASE}" "${BUILD_ID}" >> /usr/lib/os-release
sed -i "s|^LOGO=.*|LOGO=afterglow-logo|" /usr/lib/os-release
grep -q '^LOGO=' /usr/lib/os-release || echo "LOGO=afterglow-logo" >> /usr/lib/os-release

### 5. Desktop theme #########################################################
# Colours, wallpaper, logo and the "Afterglow Neon" global theme come from system_files/.
dnf5 install -y papirus-icon-theme

# Fedora's own KDE default profile also names a theme; point it at Afterglow OS too, so
# anything that reads Fedora's profile instead of /etc/xdg still gets Afterglow OS.
sed -i 's/^LookAndFeelPackage=.*/LookAndFeelPackage=org.afterglow.desktop/' \
    /usr/share/kde-settings/kde-profile/default/xdg/kdeglobals
chmod 0755 /usr/libexec/afterglow-first-login /usr/libexec/afterglow-wake

# Login screen wallpaper: /usr/lib/plasmalogin/plasmalogin.conf.d/50-afterglow.conf

gtk-update-icon-cache -f /usr/share/icons/hicolor || true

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
    # The driver must be in the early-boot image (initramfs), or NVIDIA desktops boot to black.
    dracut --no-hostonly --kver "${KVER}" --reproducible --zstd -v --add ostree \
        -f "/usr/lib/modules/${KVER}/initramfs.img"
    chmod 0600 "/usr/lib/modules/${KVER}/initramfs.img"
    sed -i "s/^VARIANT=\"\(.*\)\"/VARIANT=\"\1 · NVIDIA\"/" /usr/lib/os-release
fi

### 7. Clean up ##############################################################
dnf5 clean all
rm -rf /var/log/dnf5.log* /var/lib/dnf
