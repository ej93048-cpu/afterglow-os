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
# CachyOS tunes itself, and the glow, animations and rebranded KDE apps Dusk does without. Nor is
# there a separate Steam session: Big Picture, in the control centre, does the same.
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
usr/bin/afterglow-gamemode-session
usr/bin/afterglow-goodbye
usr/bin/afterglow-session
usr/bin/ember
usr/bin/steamos-session-select
usr/lib/afterglow-goodbye
usr/lib/bootc
usr/lib/modules-load.d
usr/lib/sddm
usr/lib/sysctl.d
usr/lib/systemd/system/afterglow-update-source.service
usr/lib/systemd/system/afterglow-update-source.timer
usr/lib/systemd/system/rpm-ostreed-automatic.service.d
usr/lib/tmpfiles.d/afterglow-session-switch.conf
usr/libexec/afterglow-first-login
usr/libexec/afterglow-gamemode-power
usr/libexec/afterglow-glow-places
usr/libexec/afterglow-power
usr/libexec/afterglow-session-switch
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
usr/share/polkit-1/actions/org.afterglow.session-switch.policy
usr/share/polkit-1/rules.d/51-afterglow-update-source.rules
usr/share/polkit-1/rules.d/52-afterglow-power.rules
usr/share/sddm
usr/share/wallpapers
usr/share/wayland-sessions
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
GAMES = "usr/lib/lumen/qml/GamesPage.qml"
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
    # The menu itself is Halflight's own (overlay/).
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
    # Halflight's own game mode (overlay/usr/libexec/halflight-game-mode) does the power
    # profile, for every game.
    ("etc/gamemode.ini", """
[custom]
; The Performance power profile while a game runs (it shows in Quick Settings), and
; back to the profile you had afterwards.
start=/usr/libexec/afterglow-gamemode-power start
end=/usr/libexec/afterglow-gamemode-power end
""", """
; Fast while a game runs is Halflight's game mode (/usr/libexec/halflight-game-mode).
"""),
    ("usr/lib/lumen/catalog.py", "Launchers, Game Mode and the performance overlay", "Launchers, game mode and the performance overlay"),
    ("usr/lib/lumen/core.py", '''def switch_to_game_mode():
    """Sign out and straight back in to Afterglow Game Mode (afterglow-session)."""
    subprocess.Popen(["afterglow-session", "gamemode"], start_new_session=True)
''', '''def game_mode_enabled():
    try:
        return json.loads(run(["/usr/libexec/halflight-game-mode", "status"])[1])["on"]
    except (ValueError, KeyError):
        return True


def set_game_mode(on):
    run(["/usr/libexec/halflight-game-mode", "on" if on else "off"])


def game_doctor_enabled():
    try:
        return json.loads(run(["/usr/libexec/halflight-game-doctor", "status"])[1])["on"]
    except (ValueError, KeyError):
        return True


def set_game_doctor(on):
    run(["/usr/libexec/halflight-game-doctor", "on" if on else "off"])
'''),
    ("usr/lib/lumen/app.py", '''    @pyqtSlot()
    def switchToGameMode(self): core.switch_to_game_mode()

''', ""),
    ("usr/lib/lumen/app.py", "        self._mangohud = core.mangohud_enabled()\n        self._games,",
     "        self._mangohud = core.mangohud_enabled()\n        self._game_mode = core.game_mode_enabled()\n        self._game_doctor = core.game_doctor_enabled()\n        self._games,"),
    ("usr/lib/lumen/app.py", '''    @pyqtProperty(bool, notify=changed)
    def mangohud(self): return self._mangohud
''', '''    @pyqtProperty(bool, notify=changed)
    def gameMode(self): return self._game_mode

    @pyqtSlot(bool)
    def setGameMode(self, on):
        core.set_game_mode(on)
        self._game_mode = core.game_mode_enabled()
        self.changed.emit()

    @pyqtProperty(bool, notify=changed)
    def gameDoctor(self): return self._game_doctor

    @pyqtSlot(bool)
    def setGameDoctor(self, on):
        core.set_game_doctor(on)
        self._game_doctor = core.game_doctor_enabled()
        self.changed.emit()

    @pyqtProperty(bool, notify=changed)
    def mangohud(self): return self._mangohud
'''),
    (GAMES, "how your games run, Game Mode and", "how your games run, game mode and"),
    (GAMES, '''        Kirigami.Heading { text: "Game Mode"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
''', '''        Kirigami.Heading { text: "Game mode"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Game mode while you play"
            description: "When you start a game, the PC switches to Fast, notifications wait in the bell "
                       + "and background updates stop. When you quit, everything goes back. Works with "
                       + "Steam, Heroic and Lutris. The control centre has the same switch."
            QQC2.Switch {
                checked: backend.gameMode
                onToggled: backend.setGameMode(checked)
                Accessible.name: "Game mode"
            }
        }

        Kirigami.Heading { text: "Game doctor"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Help when a game crashes"
            description: "When a Steam game crashes or won't start, Halflight looks for the reason and "
                       + "offers a fix, above the taskbar and in Start. Every fix can be undone, and "
                       + "nothing about your games leaves this PC."
            QQC2.Switch {
                checked: backend.gameDoctor
                onToggled: backend.setGameDoctor(checked)
                Accessible.name: "Game doctor"
            }
        }
'''),
    # Steam's own Big Picture, in the control centre, does the same without signing out.
    (GAMES, '''        SettingRow {
            title: "Play like a console"
            description: "Afterglow Game Mode runs Steam's Big Picture full screen, made for a controller, "
                       + "like a Steam Deck. Switching signs you out (open apps close) and straight into it; "
                       + "Quick Settings has the same Game Mode button. To come back, choose Switch to "
                       + "Desktop in Steam's power menu."
            QQC2.Button { text: "Switch to Game Mode"; icon.name: "input-gaming"; onClicked: backend.switchToGameMode() }
        }
''', ""),
    (GAMES, '''"While a game runs, Afterglow gives it priority over everything else and switches to "
                       + "the Performance power profile (GameMode). Lutris and Heroic games get this by "
                       + "themselves. For a Steam game,''', '''"Puts a game ahead of everything else for the processor and the disk. Lutris and "
                       + "Heroic games get this by themselves. For a Steam game,'''),
    ("usr/lib/lumen/qml/PowerPage.qml", "Game Mode switches to this", "Game mode switches to this"),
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
         "release": release["RELEASE"], "codename": edition["CODENAME"]}) + "\n")
    for folder in ("usr/bin", "usr/libexec"):
        for path in (dest / folder).iterdir():
            if path.is_file() and not path.is_symlink():
                path.chmod(0o755)


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
