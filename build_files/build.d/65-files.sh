# Afterglow Files: the Afterglow file manager (/usr/lib/afterglow-files, /usr/bin/afterglow-files),
# the "Ember Rail" design. It ships beside Glow (Dolphin), which stays the default for opening
# folders until Afterglow Files has been tried on real PCs.
# Its window is Qt Quick through PyQt6 (installed in build.sh); theme icons are SVGs.
dnf5 install -y qt6-qtsvg
QT_QPA_PLATFORM=offscreen python3 -c "import PyQt6.QtQml, PyQt6.QtQuick" >/dev/null
chmod 0755 /usr/bin/afterglow-files
