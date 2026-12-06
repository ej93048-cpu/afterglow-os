# Afterglow window glow: every window (Brave, Discord and Steam too, which draw their own
# frames) gets rounded corners and a violet-to-magenta outline; the active KDE window also
# gets a violet glow. The effect is KDE-Rounded-Corners (GPL-3.0), from its
# author's COPR, which is rebuilt for each new Plasma; settings are in /etc/xdg/kwinrc
# under [Round-Corners].
#
# Never fails the build: if the COPR hasn't caught up with a brand-new Plasma yet, the
# image ships without it and windows keep the plain Breeze look until the next build.
if dnf5 -y copr enable matinlotfali/KDE-Rounded-Corners \
        && dnf5 install -y kwin-effect-roundcorners; then
    echo "==> window glow: kwin-effect-roundcorners $(rpm -q --qf '%{VERSION}' kwin-effect-roundcorners)"
else
    echo "==> window glow: kwin-effect-roundcorners not available for this Plasma; skipped"
fi
dnf5 -y copr disable matinlotfali/KDE-Rounded-Corners >/dev/null 2>&1 || true
rm -f /etc/yum.repos.d/_copr*KDE-Rounded-Corners*.repo
