# Afterglow Clips: Meta+Alt+G saves the last 30 seconds of a game to ~/Videos/Clips, and
# a "Clip saved" pill pops up with a button to play it (/usr/libexec/afterglow-clips,
# the afterglow-clips user service and the org.afterglow.clips widget).
#
# The recorder is gpu-screen-recorder (GPL-3.0), from the COPR its Fedora packager
# rebuilds from upstream. Never fails the build: without it the image ships with the
# shortcut showing "Clips aren't available" and nothing recording in the background.
if dnf5 -y copr enable brycensranch/gpu-screen-recorder-git \
        && dnf5 install -y gpu-screen-recorder; then
    echo "==> clips: gpu-screen-recorder $(rpm -q --qf '%{VERSION}' gpu-screen-recorder)"
    # Screen capture straight from the display needs this helper to hold CAP_SYS_ADMIN
    # (the package sets it too; this keeps it if a newer package stops doing so).
    if [ -x /usr/bin/gsr-kms-server ]; then setcap cap_sys_admin+ep /usr/bin/gsr-kms-server; fi
else
    echo "==> clips: gpu-screen-recorder not available; skipped"
fi
dnf5 -y copr disable brycensranch/gpu-screen-recorder-git >/dev/null 2>&1 || true
rm -f /etc/yum.repos.d/_copr*gpu-screen-recorder*.repo
systemctl --global enable afterglow-clips.service
