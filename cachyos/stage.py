#!/usr/bin/python3
"""Put Halflight OS's files together: stage.py REPO DEST

Most of the desktop is shared with the Fedora image (../system_files). This copies the
shared files it needs, makes the changes below for CachyOS and the calmer Dusk look, and
adds the files in overlay/. Every change must find the text it replaces, so when a shared
file moves on the build stops here instead of shipping something half changed.
"""
import json
import re
import shutil
import sys
from pathlib import Path

# Shared files that make no sense on CachyOS: image updates (rpm-ostree, bootc), settings
# CachyOS tunes itself, and the glow, animations and rebranded KDE apps Dusk does without.
LEFT_OUT = """
etc/afterglow
etc/xdg/breezerc
etc/xdg/dolphinrc
etc/xdg/kdeglobals
etc/xdg/kscreenlockerrc
etc/xdg/ksplashrc
etc/xdg/kwinrc
etc/xdg/plasma-workspace
etc/xdg/plasmanotifyrc
etc/xdg/plasmarc
etc/xdg/systemmonitorrc
usr/bin/afterglow-goodbye
usr/bin/ember
usr/lib/afterglow-goodbye
usr/lib/bootc
usr/lib/modules-load.d
usr/lib/sddm
usr/lib/sysctl.d
usr/lib/systemd/system/afterglow-update-source.service
usr/lib/systemd/system/afterglow-update-source.timer
usr/lib/systemd/system/rpm-ostreed-automatic.service.d
usr/libexec/afterglow-first-login
usr/libexec/afterglow-glow-places
usr/libexec/afterglow-power
usr/libexec/afterglow-storage-admin
usr/libexec/afterglow-update-source
usr/libexec/afterglow-updates-admin
usr/share/afterglow/ember
usr/share/applications/afterglow-goodbye.desktop
usr/share/color-schemes
usr/share/icons/hicolor/scalable/apps/ember.svg
usr/share/icons/hicolor/scalable/apps/org.afterglow.glow.svg
usr/share/kwin
usr/share/kxmlgui5
usr/share/plasma/desktoptheme
usr/share/plasma/look-and-feel
usr/share/plasma/plasmoids/org.afterglow.welcome
usr/share/plasma/shells
usr/share/plasma/wallpapers
usr/share/plymouth
usr/share/polkit-1/rules.d/51-afterglow-update-source.rules
usr/share/polkit-1/rules.d/52-afterglow-power.rules
usr/share/sddm
usr/share/wallpapers
""".split()

# Neon violet, magenta and ember become one quiet blue (dark enough for white text).
COLOURS = {"#8b5cf6": "#4a80ab", "#7c3aed": "#3a6d94", "#6d28d9": "#2f4658", "#2e1065": "#2b333d",
           "#d946ef": "#4a80ab", "#c026d3": "#4a80ab", "#a78bfa": "#9cc6e6", "#c4b5fd": "#bcd9ed",
           "#f0abfc": "#bcd9ed", "#f97316": "#4a80ab", "#fb923c": "#7fb2d9", "#fdba74": "#cfe2f0",
           "#7c2d12": "#2b333d", "#161822": "#1c2229", "#7c4ff0": "#4a80ab", "#c23fd9": "#4a80ab",
           "#ea580c": "#4a80ab", "#e879f9": "#9cc6e6", "#b9a6ff": "#9cc6e6", "#f5d0fe": "#dcebf5",
           "#fed7aa": "#cfe2f0", "#1a0b02": "#10202c",
           # the violet-black windows and lilac text of Files and Settings
           "#100b1c": "#1c2229", "#130d22": "#171c22", "#0d0a16": "#171c22", "#120f1c": "#171c22",
           "#1b1230": "#222932", "#2a2340": "#2b333d", "#4a3d5c": "#38424e", "#3b3550": "#38424e",
           "#ece9f5": "#e6eaee", "#ece9f7": "#e6eaee", "#a8a2bd": "#a0abb7", "#9a96b3": "#a0abb7",
           "#8d87a3": "#85909c", "#5d5775": "#596470", "#d8d4e8": "#cfd6dd", "#d9d6ea": "#cfd6dd",
           # the same neon colours written as Qt.rgba(...)
           "0.545, 0.361, 0.965": "0.498, 0.698, 0.851", "0.851, 0.275, 0.937": "0.498, 0.698, 0.851",
           "0.976, 0.451, 0.086": "0.498, 0.698, 0.851", "0.769, 0.710, 0.992": "1, 1, 1"}
LAUNCHER = "usr/share/plasma/plasmoids/org.afterglow.launcher/contents/ui/"
WELCOME = "usr/lib/afterglow-welcome/main.qml"

# (file, text it has now, text it gets)
EDITS = [
    # Start: a flat mark that opens the menu in the middle of the taskbar.
    (LAUNCHER + "main.qml", "readonly property bool pillStyle: !withSearch && (Plasmoid.location === PlasmaCore.Types.TopEdge\n"
     "                                                            || Plasmoid.location === PlasmaCore.Types.BottomEdge)",
     "readonly property bool pillStyle: false"),
    (LAUNCHER + "main.qml", 'Plasmoid.icon: Plasmoid.configuration.icon || "afterglow-logo"',
     'Plasmoid.icon: Plasmoid.configuration.icon && Plasmoid.configuration.icon !== "afterglow-logo"'
     ' ? Plasmoid.configuration.icon : "afterglow-mark"'),
    (LAUNCHER + "main.qml", "Math.round(parent.height * 0.08)", "Math.round(parent.height * 0.24)"),
    (LAUNCHER + "main.qml", "            layer.enabled: true\n", "            layer.enabled: false\n"),
    # The menu itself.
    (LAUNCHER + "FullView.qml", '''    function goodbye(action) {
        view.launcher.expanded = false;
        runner.connectSource("setsid -f afterglow-goodbye " + action + " >/dev/null 2>&1");
    }
''', ""),
    (LAUNCHER + "FullView.qml", "Layout.preferredHeight: Kirigami.Units.gridUnit * 40", "Layout.preferredHeight: Kirigami.Units.gridUnit * 36"),
    (LAUNCHER + "FullView.qml", "        level: 5\n        color: Kirigami.Theme.highlightColor\n", "        level: 5\n        opacity: 0.75\n"),
    (LAUNCHER + "FullView.qml", 'text: i18n("JUMP BACK IN")\n            color: "#fdba74"', 'text: i18n("Jump back in")'),
    (LAUNCHER + "FullView.qml", 'i18n("ALL APPS") : view.page === 2 ? i18n("SERVERS") : i18n("PINNED")',
     'i18n("All apps") : view.page === 2 ? i18n("Servers") : i18n("Pinned")'),
    (LAUNCHER + "FullView.qml", "entry.modelData.heading.toUpperCase()", "entry.modelData.heading"),
    (LAUNCHER + "FullView.qml", 'view.goodbye("reboot")', "{ view.launcher.expanded = false; session.requestReboot(); }"),
    (LAUNCHER + "FullView.qml", 'onClicked: view.goodbye("shutdown")', "onClicked: { view.launcher.expanded = false; session.requestShutdown(); }"),
    (LAUNCHER + "FullView.qml", '''                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: shutDown.containsMouse ? "#e160f5" : "#b13fd0" }
                                GradientStop { position: 1; color: shutDown.containsMouse ? "#ea580c" : "#c2410c" }
                            }''', "                            color: Qt.rgba(1, 1, 1, shutDown.containsMouse ? 0.12 : 0)"),
    (LAUNCHER + "GameCard.qml", '"#c2410c"', '"#2f4658"'),
    (WELCOME, "Pick your glow", "Pick a colour"),
    (WELCOME, "The accent colour lights up buttons, highlights and the taskbar.", "The accent colour is used for buttons and whatever is selected."),
    (WELCOME, '{ icon: "preferences-desktop-wallpaper", title: "Living wallpaper", text: "The glow breathes and drifts, sparks rise, and it follows the time of day. Right-click the desktop to pick a scene." }',
     '{ icon: "edit-undo", title: "Restore points", text: "Your PC saves one before every system update, if it was set up with snapshots. Pick one in Afterglow Updates or in the boot menu to go back." }'),
    (WELCOME, '"Afterglow violet", colour: "#8b5cf6"', '"Dusk blue", colour: "#7fb2d9"'),
    (WELCOME, '"Neon magenta", colour: "#d946ef"', '"Horizon amber", colour: "#e6a95c"'),
    # Pinned in Start: KDE fills a new menu from the first list, and the second is ours.
    ("usr/share/afterglow/xdg/kicker-extra-favoritesrc",
     "steam.desktop;net.lutris.Lutris.desktop;preferred://browser;org.kde.dolphin.desktop;org.kde.konsole.desktop;org.kde.discover.desktop;org.afterglow.Settings.desktop",
     "steam.desktop;com.heroicgameslauncher.hgl.desktop;net.lutris.Lutris.desktop;preferred://browser;com.discordapp.Discord.desktop;com.anthropic.Claude.desktop;com.protonvpn.www.desktop;org.kde.dolphin.desktop;org.kde.konsole.desktop;org.kde.discover.desktop;org.afterglow.Settings.desktop"),
    ("usr/share/plasma/plasmoids/org.afterglow.launcher/contents/config/main.xml",
     "steam.desktop,net.lutris.Lutris.desktop,preferred://browser,org.kde.dolphin.desktop,org.kde.konsole.desktop,org.kde.discover.desktop,org.afterglow.Settings.desktop",
     "steam.desktop,com.heroicgameslauncher.hgl.desktop,net.lutris.Lutris.desktop,preferred://browser,com.discordapp.Discord.desktop,com.anthropic.Claude.desktop,com.protonvpn.www.desktop,org.kde.dolphin.desktop,org.kde.konsole.desktop,org.kde.discover.desktop,org.afterglow.Settings.desktop"),
    # The first page sits in the middle of the window.
    (WELCOME, '''// 0 — Hello
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 2
                    Item { Layout.fillHeight: true }''', '''// 0 — Hello
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 2
                    Item { Layout.fillWidth: true; Layout.fillHeight: true }'''),
    # The same frame rate switch as the control centre's.
    ("usr/lib/lumen/core.py", '''def mangohud_enabled():
    try:
        return "MANGOHUD=1" in MANGOHUD_ENV.read_text()
    except OSError:
        return False
''', '''def mangohud_enabled():
    try:
        return json.loads(run(["/usr/libexec/halflight-fps", "status"])[1])["on"]
    except (ValueError, KeyError):
        return False
'''),
    ("usr/lib/lumen/core.py", '''def set_mangohud(on):
    if on:
        MANGOHUD_ENV.parent.mkdir(parents=True, exist_ok=True)
        MANGOHUD_ENV.write_text("# Written by Afterglow Settings (Games > Performance overlay)\\nMANGOHUD=1\\n")
    else:
        try:
            MANGOHUD_ENV.unlink()
        except FileNotFoundError:
            pass
    # Takes effect for apps started from now on in this session too.
    run(["systemctl", "--user", "set-environment" if on else "unset-environment",
         "MANGOHUD=1" if on else "MANGOHUD"])
    run(["dbus-update-activation-environment", "--systemd", "MANGOHUD=" + ("1" if on else "0")])''', '''def set_mangohud(on):
    run(["/usr/libexec/halflight-fps", "on" if on else "off"])'''),
    ("usr/lib/lumen/qml/GamesPage.qml", '"Quick Settings has the same', '"The control centre has the same'),
    (WELCOME, 'title: "Quick Settings", text: "Click the network/volume icons on the taskbar for Wi-Fi, Bluetooth, sound output, Do Not Disturb, performance mode and refresh rate."',
     'title: "Control centre", text: "Click the network and volume icons on the taskbar, or press Meta+C, for Wi-Fi, Bluetooth, sound, brightness, performance, clips and controllers."'),
    # Still wallpapers only.
    ("usr/lib/lumen/qml/AppearancePage.qml", '''        SettingRow {
            title: "Living wallpaper"
            description: "The Afterglow wallpapers' glow slowly breathes and follows the time of day. Uses next to no power, and pauses under full-screen games."
            enabled: !!page.wall.scene
            QQC2.Switch {
                checked: page.living
                onToggled: backend.setScene(page.wall.scene || "Afterglow", checked)
            }
        }

''', ""),
    ("usr/lib/lumen/settings_sys.py", '"scene": pkg.name if pkg.name.startswith("Afterglow") else ""', '"scene": ""'),
    ("usr/lib/lumen/settings_sys.py", 'key=lambda w: (not w["scene"], w["id"] != "Afterglow", w["name"].lower())',
     'key=lambda w: (not w["id"].startswith("Halflight"), w["id"] != "HalflightDusk", w["name"].lower())'),
    ("usr/lib/afterglow-files/qml/GamesView.qml", '"#7e22ce"', '"#3a6d94"'),
    ("usr/lib/afterglow-files/qml/GamesView.qml", '["#4a044e", "#be185d"]', '["#3b2a1c", "#b9604a"]'),
    ("usr/lib/afterglow-files/qml/GamesView.qml", '"#a21caf"', '"#6c7783"'),
    # Headings in normal letters.
    ("usr/lib/afterglow-files/qml/FileView.qml", "Font.AllUppercase", "Font.MixedCase"),
    ("usr/lib/afterglow-files/qml/SectionLabel.qml", "Font.AllUppercase", "Font.MixedCase"),
    ("usr/lib/afterglow-updates/main.qml", "codename.toUpperCase()", "codename"),
    (WELCOME, '"AFTERGLOW OS · " + codename.toUpperCase()', '"Afterglow OS · " + codename'),
    ("usr/lib/afterglow-updates/main.qml", "font.letterSpacing: 3\n", "\n"),
    (WELCOME, "font.letterSpacing: 3\n", "\n"),
    ("usr/lib/lumen/qml/Main.qml", '"MORE SETTINGS"', '"More settings"'),
    ("usr/lib/lumen/qml/Main.qml", "section.modelData.more ? section.modelData.title : section.modelData.title.toUpperCase()", "section.modelData.title"),
    ("usr/lib/afterglow-files/main.qml", 'text: "Open this folder in Glow"; iconName: "org.afterglow.glow"',
     'text: "Open this folder in Dolphin"; iconName: "org.kde.dolphin"'),
    ("usr/lib/lumen/settings_sys.py", 'name = rel.get("PRETTY_NAME") or rel.get("NAME") or "Afterglow OS"',
     'info = json.loads(Path("/usr/share/afterglow/image-info.json").read_text())\n'
     '    name = f\'{info["name"]} {info["release"]} ({info["codename"]})\''),
    ("usr/lib/lumen/settings_sys.py", '''    {"name": "Afterglow violet", "colour": "#8b5cf6"},
    {"name": "Neon magenta", "colour": "#d946ef"},
    {"name": "Ember", "colour": "#f97316"},
''', '''    {"name": "Dusk blue", "colour": "#7fb2d9"},
    {"name": "Horizon amber", "colour": "#e6a95c"},
'''),
]


def tree(repo, dest):
    src = repo / "system_files"
    skip = {src / p for p in LEFT_OUT}
    missing = [str(p.relative_to(src)) for p in skip if not p.exists()]
    if missing:
        sys.exit("stage.py: LEFT_OUT names things that aren't there: " + ", ".join(sorted(missing)))

    def ignore(folder, names):
        return [n for n in names if Path(folder) / n in skip or n == "__pycache__"]
    shutil.copytree(src, dest, symlinks=True, ignore=ignore, dirs_exist_ok=True)


def edit(dest):
    for name, old, new in EDITS:
        path = dest / name
        text = path.read_text()
        if old not in text:
            sys.exit(f"stage.py: {name} no longer contains: {old[:80]!r}")
        path.write_text(text.replace(old, new) if old else text)
    # The ember seam and warm glow where the menu met the old taskbar.
    path = dest / LAUNCHER / "FullView.qml"
    text, n = re.subn(r"    // The ember: where.*?(?=    component SectionHeading)", "", path.read_text(), flags=re.S)
    if n != 1:
        sys.exit("stage.py: the ember seam in FullView.qml has changed")
    path.write_text(text)
    # The blurred halo behind the taskbar pills.
    for name in ("clips", "controllers", "downloads", "nowplaying"):
        path = dest / f"usr/share/plasma/plasmoids/org.afterglow.{name}/contents/ui/main.qml"
        text, n = re.subn(r"\bblurEnabled: true", "visible: false", path.read_text())
        if not n:
            sys.exit(f"stage.py: no halo found in the {name} pill")
        # Plasma 6.8 ignores a compact representation that has no full one beside it.
        for old, new in (("    preferredRepresentation: compactRepresentation\n", "    preferredRepresentation: fullRepresentation\n"),
                         ("    compactRepresentation: Item {", "    fullRepresentation: Item {")):
            if text.count(old) != 1:
                sys.exit(f"stage.py: the {name} pill has changed")
            text = text.replace(old, new)
        if name != "clips":         # on the taskbar, the bar is the background
            old = "color: root.bg\n        border.width: 1\n"
            if text.count(old) != 1:
                sys.exit(f"stage.py: the {name} pill has changed")
            # It is only as tall as the taskbar: no margins, and lines closer together.
            tight = ("            anchors.topMargin: Kirigami.Units.smallSpacing\n"
                     "            anchors.bottomMargin: Kirigami.Units.smallSpacing\n")
            if text.count(tight) != 1:
                sys.exit(f"stage.py: the {name} pill's margins have changed")
            text = text.replace(tight, "")
            text = text.replace("spacing: 3\n", "spacing: root.docked ? 0 : 3\n")
            text = text.replace('(root.frame_d.source === "os" ? "system-software-update" : "download")', '"download"')
            text = text.replace(old, 'color: root.docked ? "transparent" : root.bg\n        border.width: root.docked ? 0 : 1\n')
        path.write_text(text)


def recolour(dest):
    pattern = re.compile("|".join(map(re.escape, COLOURS)), re.I)
    for path in list(dest.rglob("*.qml")) + list(dest.rglob("*.svg")):
        text = path.read_text()
        new = pattern.sub(lambda m: COLOURS[m.group().lower()], text)
        if new != text:
            path.write_text(new)


def rename(dest):
    """Everything people see says Halflight. Lowercase names (commands, app IDs, settings
    folders) stay, so a backup made on Afterglow OS restores here with its settings."""
    for path in sorted(dest.rglob("*"), key=lambda p: -len(p.parts)):
        if path.is_file() and not path.is_symlink():
            try:
                text = path.read_text()
            except UnicodeDecodeError:
                text = ""
            new = re.sub(r"AFTERGLOW(?!_)", "HALFLIGHT", text.replace("Afterglow", "Halflight"))
            new = new.replace("qdbus-qt6", "qdbus6")          # Fedora's name for it
            if new != text:
                path.write_text(new)
        if "Afterglow" in path.name:
            path.rename(path.with_name(path.name.replace("Afterglow", "Halflight")))


def conf(path):
    return dict(re.findall(r'^(\w+)="([^"]*)"', path.read_text(), re.M))


def main(repo, dest):
    here = repo / "cachyos"
    release, edition = conf(repo / "build_files/release.conf"), conf(here / "edition.conf")
    tree(repo, dest)
    # KDE defaults go in our own folder, put ahead of the others by env/20-afterglow.sh, so
    # they never clash with files CachyOS packages own.
    shutil.move(dest / "etc/xdg", dest / "xdg")
    login = "autostart/afterglow-first-login.desktop"
    (dest / "etc/xdg/autostart").mkdir(parents=True)
    shutil.move(dest / "xdg" / login, dest / "etc/xdg" / login)
    shutil.move(dest / "xdg", dest / "usr/share/afterglow/xdg")
    edit(dest)
    recolour(dest)
    rename(dest)
    shutil.copytree(here / "overlay", dest, symlinks=True, dirs_exist_ok=True)
    (dest / "usr/share/afterglow/image-info.json").write_text(json.dumps(
        {"name": edition["OS_NAME"], "edition": "cachyos", "base": "cachyos",
         "release": release["RELEASE"], "codename": release["CODENAME"]}) + "\n")
    for folder in ("usr/bin", "usr/libexec"):
        for path in (dest / folder).iterdir():
            if path.is_file() and not path.is_symlink():
                path.chmod(0o755)


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
