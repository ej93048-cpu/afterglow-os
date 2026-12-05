# Glow: the Afterglow OS file explorer, built on KDE's Dolphin.
#
# Dolphin stays installed under its own ID (org.kde.dolphin), so everything that opens
# folders, the Meta+E shortcut, "Open with", the taskbar pin and Start menu favourites
# keep working. Only what people see changes: the name, the icon and the window title.
# Defaults for new accounts live in system_files/ (etc/xdg/dolphinrc, the toolbar in
# usr/share/kxmlgui5/dolphin/, the sidebar seeded by /usr/libexec/afterglow-glow-places).

GLOW_DESKTOP=/usr/share/applications/org.kde.dolphin.desktop
test -f "$GLOW_DESKTOP" || { echo "Glow: $GLOW_DESKTOP is missing (is Dolphin installed?)"; exit 1; }

# Start menu, taskbar, "Open with", Default Applications: one entry, called Glow.
# Translated names are dropped, or other languages would still say "Dolphin".
sed -i \
    -e '/^\(Name\|GenericName\|Comment\)\[/d' \
    -e 's/^Name=.*/Name=Glow/' \
    -e 's/^GenericName=.*/GenericName=File Explorer/' \
    -e 's/^Comment=.*/Comment=Browse and manage your files/' \
    -e 's/^Icon=.*/Icon=org.afterglow.glow/' \
    -e 's/^Keywords=\(.*\)/Keywords=glow;dolphin;file explorer;\1/' \
    -e '/^Keywords\[/d' \
    "$GLOW_DESKTOP"
grep -q '^Name=Glow$' "$GLOW_DESKTOP"
grep -q '^Icon=org.afterglow.glow$' "$GLOW_DESKTOP"

# Software centre (Discover) listing.
GLOW_META=/usr/share/metainfo/org.kde.dolphin.appdata.xml
if [ -f "$GLOW_META" ]; then
    sed -i -e 's|<name>Dolphin</name>|<name>Glow</name>|' -e '/<name xml:lang=/d' "$GLOW_META"
fi

# Window title ("Documents — Glow") and About dialog. Qt appends the application's display
# name to every window title; Dolphin sets it from one translatable string, "Dolphin"
# (context "@title"), with no setting to change it. Swap that one string in the binary for
# "Glow" (same length with padding, so nothing else moves). Skipped with a warning if the
# binary doesn't look as expected, e.g. after a Dolphin update; nothing else depends on it.
python3 -I - <<'PY'
import re, sys
path = "/usr/bin/dolphin"
data = bytearray(open(path, "rb").read())
hits = [m.start() for m in re.finditer(rb"\x00@title\x00Dolphin\x00", data)]
if len(hits) != 1:
    print(f"Glow: WARNING: found {len(hits)} copies of Dolphin's title string; window titles keep 'Dolphin'")
    sys.exit(0)
start = hits[0] + len(b"\x00@title\x00")
data[start:start + 7] = b"Glow\x00\x00\x00"
open(path, "wb").write(data)
print("Glow: window title set")
PY
QT_QPA_PLATFORM=offscreen dolphin --version     # still starts after the patch

chmod 0755 /usr/libexec/afterglow-glow-places /usr/libexec/afterglow-copy-to-server
