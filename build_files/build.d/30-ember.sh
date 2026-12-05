# Ember: the Afterglow OS system monitor = KDE's Plasma System Monitor, rebranded.
# The app ID (org.kde.plasma-systemmonitor), its D-Bus name and Meta+Esc shortcut stay,
# so nothing that points at System Monitor breaks; it just shows up as Ember.
# Files: /usr/bin/ember (launcher), hicolor "ember" icon, /usr/share/afterglow/ember/*.page.

# 1. Default pages. plasma-systemmonitor reads *.page from every
#    $XDG_DATA_DIRS/plasma-systemmonitor folder, with the user's copy in
#    ~/.local/share/plasma-systemmonitor taking precedence, so replacing the system
#    copies changes the defaults while users' own edits still win. KDE's translated
#    page titles (Title[de]=...) are carried over into ours.
ember_pages=/usr/share/afterglow/ember
for page in "$ember_pages"/*.page; do
    name="${page##*/}"
    dest="/usr/share/plasma-systemmonitor/$name"
    titles="$(mktemp)"
    if [ -f "$dest" ]; then
        awk '/^\[/{inpage = ($0 == "[page]")} inpage && /^Title\[/' "$dest" > "$titles"
    fi
    awk -v titles="$titles" '
        { print }
        /^\[/ { inpage = ($0 == "[page]") }
        inpage && /^Title=/ { while ((getline line < titles) > 0) print line }
    ' "$page" > "$dest"
    rm -f "$titles"
done

# 2. Name and icon: Ember in the Start menu, KRunner, the taskbar and the shortcut
#    settings. Edited in place (not replaced) so upstream's actions and keys stay.
#    Translated names are dropped (Ember is Ember in every language); the generic
#    name keeps its translations so the menu still says "System Monitor" underneath.
for f in /usr/share/applications/org.kde.plasma-systemmonitor.desktop \
         /usr/share/kglobalaccel/org.kde.plasma-systemmonitor.desktop; do
    [ -f "$f" ] || continue
    sed -i \
        -e '/^\[Desktop Entry\]/,/^\[/{/^Name\[/d;s/^Name=.*/Name=Ember/}' \
        -e '/^\[Desktop Entry\]/,/^\[/{/^Comment\[/d;s/^Comment=.*/Comment=See what is using your CPU, GPU and memory/}' \
        -e '/^\[Desktop Entry\]/,/^\[/{s/^Icon=.*/Icon=ember/;s/^Keywords=\(.*\)/Keywords=ember;\1/;/^Keywords\[/s/=/=ember;/}' \
        -e 's/^Exec=plasma-systemmonitor/Exec=ember/' \
        "$f"
done
f=/usr/share/plasma/kinfocenter/externalmodules/kcm_external_plasma-systemmonitor.desktop
if [ -f "$f" ]; then
    sed -i -e '/^Name\[/d' -e 's/^Name=.*/Name=Ember/' -e 's/^Icon=.*/Icon=ember/' \
        -e 's/^Exec=plasma-systemmonitor/Exec=ember/' "$f"
fi

# 3. Window title and About page: "Ember" instead of "System Monitor" via the
#    app's translation catalogs (see 30-ember-mo.py).
python3 /ctx/build.d/30-ember-mo.py
