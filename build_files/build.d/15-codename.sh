# Release codename under the Afterglow branding (V27): startup splash, boot screen and
# login screen. The installer gets it in scripts/brand-iso.sh; Afterglow Welcome and
# Afterglow Updates read it from /usr/share/afterglow/image-info.json at run time.
# Sourced by build.sh (RELEASE and CODENAME come from release.conf).
python3 /ctx/brand-codename.py "${CODENAME}" 15 \
    /usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images/wordmark.png
python3 /ctx/brand-codename.py "${CODENAME}" 12 \
    /usr/share/plymouth/themes/afterglow/watermark.png
sed -i '/^codename=/d' /usr/share/sddm/themes/afterglow/theme.conf
echo "codename=${CODENAME}" >> /usr/share/sddm/themes/afterglow/theme.conf
