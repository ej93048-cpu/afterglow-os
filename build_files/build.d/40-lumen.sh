# Afterglow Settings (/usr/lib/lumen, /usr/bin/afterglow-settings; `lumen` is its old name).
#
# It replaces KDE's System Settings. The plasma-systemsettings package itself stays
# (other Plasma packages can require it, and removing it could take them along), so it
# is taken out of everything people see and its command leads to Afterglow Settings:
#   - /usr/bin/systemsettings is our small wrapper. Every way into KDE's app goes through
#     that command (Plasma's "Configure…" buttons and applets use it, KRunner too), so
#     each lands on the matching Afterglow page, or on the one KDE module asked for in
#     its own window (kcmshell6) when we don't draw that page ourselves.
#   - KDE's System Settings menu entries are hidden.
#   - KDE's own app is kept out of sight in /usr/libexec/afterglow/kde-systemsettings,
#     only as a way back if Afterglow Settings ever fails to start.

# BlueZ from Python (Bluetooth page) and kcmshell6 (KDE modules in their own window).
# Both normally come with Kinoite; this just makes sure.
dnf5 install -y python3-dbus kf6-kcmutils

real=/usr/bin/systemsettings
if [ -f "$real" ] && ! grep -q "afterglow-settings" "$real" 2>/dev/null; then
    install -d /usr/libexec/afterglow
    mv "$real" /usr/libexec/afterglow/kde-systemsettings
fi
cat > /usr/bin/systemsettings <<'SH'
#!/usr/bin/bash
# KDE's System Settings is replaced by Afterglow Settings (build_files/build.d/40-lumen.sh).
exec /usr/bin/afterglow-settings "$@"
SH
chmod 755 /usr/bin/systemsettings

# Hide KDE's entries for it. Taskbar and Start pins people already have point at
# systemsettings.desktop, so it is renamed too: such a pin shows as Afterglow Settings
# (its Exec, `systemsettings`, already leads there). Only the main group changes.
for f in /usr/share/applications/systemsettings.desktop \
         /usr/share/applications/kdesystemsettings.desktop \
         /usr/share/applications/org.kde.systemsettings.desktop; do
    [ -f "$f" ] || continue
    python3 - "$f" <<'PY'
import re, sys
path = sys.argv[1]
out, main = [], False
for line in open(path, encoding="utf-8").read().splitlines():
    if line.startswith("["):
        main = line == "[Desktop Entry]"
        out.append(line)
        if main:
            out += ["Name=Settings", "GenericName=Afterglow Settings", "Icon=afterglow-lumen", "NoDisplay=true"]
        continue
    if main and re.match(r"(Name|GenericName|Comment|Icon|NoDisplay)(\[[^]]*\])?=", line):
        continue
    out.append(line)
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
done
# Its D-Bus activation file, if this Plasma has one, would start KDE's app directly.
rm -f /usr/share/dbus-1/services/org.kde.systemsettings.service

# Afterglow Settings needs PyQt6 (installed in build.sh), with its D-Bus module, and
# the two above.
python3 -c "import PyQt6.QtCore, PyQt6.QtDBus, dbus" >/dev/null
command -v kcmshell6 >/dev/null
