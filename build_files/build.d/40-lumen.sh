# Lumen: Afterglow's settings app (/usr/lib/lumen, /usr/bin/lumen).
# It replaces KDE's System Settings as the entry people see in the Start menu and
# search. System Settings itself stays installed: Lumen's "All settings" tile, its
# right-click "All KDE settings" action and `systemsettings` still open it, and KDE's
# own shortcuts into single pages (e.g. "Configure Display Settings…") keep working.
f=/usr/share/applications/systemsettings.desktop
if [ -f "$f" ]; then
    # NoDisplay goes in the main [Desktop Entry] group only (not the Actions groups).
    sed -i '/^NoDisplay=/d' "$f"
    sed -i '0,/^\[Desktop Entry\]$/s//[Desktop Entry]\nNoDisplay=true/' "$f"
fi
# Lumen's KDE-module search reads plugin metadata through PyQt6 (installed in build.sh).
python3 -c "import PyQt6.QtCore" >/dev/null
