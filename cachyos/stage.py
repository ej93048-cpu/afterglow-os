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
usr/share/kwin
usr/share/kxmlgui5
usr/share/plasma/desktoptheme
usr/share/plasma/look-and-feel
usr/share/plasma/plasmoids/org.afterglow.nowplaying
usr/share/plasma/plasmoids/org.afterglow.welcome
usr/share/plasma/shells
usr/share/plymouth
usr/share/polkit-1/rules.d/51-afterglow-update-source.rules
usr/share/polkit-1/rules.d/52-afterglow-power.rules
usr/share/sddm
""".split()

# Neon violet, magenta and ember become one soft violet (dark enough for white text).
COLOURS = {"#8b5cf6": "#8776c6", "#7c3aed": "#6f60ad", "#6d28d9": "#4d4870", "#2e1065": "#2b2e38",
           "#d946ef": "#8776c6", "#c026d3": "#8776c6", "#a78bfa": "#b9abe6", "#c4b5fd": "#c9bfee",
           "#f0abfc": "#c9bfee", "#f97316": "#8776c6", "#fb923c": "#a898dc", "#fdba74": "#d8d0f0",
           "#7c2d12": "#2b2e38", "#161822": "#1e2027", "#7c4ff0": "#8776c6", "#c23fd9": "#8776c6",
           "#ea580c": "#8776c6", "#e879f9": "#b9abe6", "#b9a6ff": "#b9abe6", "#f5d0fe": "#e4dff5",
           "#fed7aa": "#d8d0f0", "#1a0b02": "#1a1626",
           # the violet-black windows and lilac text of Files and Settings
           "#100b1c": "#1e2027", "#130d22": "#191b21", "#0d0a16": "#191b21", "#120f1c": "#191b21",
           "#1b1230": "#23262e", "#2a2340": "#2b2e38", "#4a3d5c": "#353944", "#3b3550": "#353944",
           "#ece9f5": "#e8e8ec", "#ece9f7": "#e8e8ec", "#a8a2bd": "#a6a8b3", "#9a96b3": "#a6a8b3",
           "#8d87a3": "#8a8d99", "#5d5775": "#5c5f6b", "#d8d4e8": "#d4d5db", "#d9d6ea": "#d4d5db",
           # the same neon colours written as Qt.rgba(...)
           "0.545, 0.361, 0.965": "0.659, 0.596, 0.863", "0.851, 0.275, 0.937": "0.659, 0.596, 0.863",
           "0.976, 0.451, 0.086": "0.659, 0.596, 0.863", "0.769, 0.710, 0.992": "1, 1, 1"}
LAUNCHER = "usr/share/plasma/plasmoids/org.afterglow.launcher/contents/ui/"
WELCOME = "usr/lib/afterglow-welcome/main.qml"

# (file, text it has now, text it gets)
EDITS = [
    # Start: a flat mark that opens the menu right above itself.
    (LAUNCHER + "main.qml", "readonly property bool pillStyle: !withSearch && (Plasmoid.location === PlasmaCore.Types.TopEdge\n"
     "                                                            || Plasmoid.location === PlasmaCore.Types.BottomEdge)",
     "readonly property bool pillStyle: false"),
    (LAUNCHER + "main.qml", 'Plasmoid.icon: Plasmoid.configuration.icon || "afterglow-logo"',
     'Plasmoid.icon: Plasmoid.configuration.icon && Plasmoid.configuration.icon !== "afterglow-logo"'
     ' ? Plasmoid.configuration.icon : "afterglow-mark"'),
    (LAUNCHER + "main.qml", "Math.round(parent.height * 0.08)", "Math.round(parent.height * 0.24)"),
    (LAUNCHER + "main.qml", "            layer.enabled: true\n", "            layer.enabled: false\n"),
    (LAUNCHER + "main.qml", "if (root.centreAnchor || !Window.window", "if (true || root.centreAnchor || !Window.window"),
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
    (LAUNCHER + "GameCard.qml", '"#c2410c"', '"#4d4870"'),
    (WELCOME, "Pick your glow", "Pick a colour"),
    (WELCOME, "The accent colour lights up buttons, highlights and the taskbar.", "The accent colour is used for buttons and whatever is selected."),
    (WELCOME, '{ icon: "preferences-desktop-wallpaper", title: "Living wallpaper", text: "The glow breathes and drifts, sparks rise, and it follows the time of day. Right-click the desktop to pick a scene." }',
     '{ icon: "edit-undo", title: "Restore points", text: "Your PC saves one before every system update, if it was set up with snapshots. Pick one in Afterglow Updates or in the boot menu to go back." }'),
    (WELCOME, '"Afterglow violet", colour: "#8b5cf6"', '"Dusk violet", colour: "#a898dc"'),
    (WELCOME, '"Neon magenta", colour: "#d946ef"', '"Heather", colour: "#c58fb8"'),
    # Headings in normal letters.
    ("usr/lib/afterglow-files/qml/FileView.qml", "Font.AllUppercase", "Font.MixedCase"),
    ("usr/lib/afterglow-files/qml/SectionLabel.qml", "Font.AllUppercase", "Font.MixedCase"),
    ("usr/lib/afterglow-updates/main.qml", "codename.toUpperCase()", "codename"),
    (WELCOME, '"AFTERGLOW OS · " + codename.toUpperCase()', '"Afterglow OS · " + codename'),
    ("usr/lib/lumen/qml/Main.qml", '"MORE SETTINGS"', '"More settings"'),
    ("usr/lib/lumen/qml/Main.qml", "section.modelData.more ? section.modelData.title : section.modelData.title.toUpperCase()", "section.modelData.title"),
    ("usr/lib/afterglow-files/main.qml", 'text: "Open this folder in Glow"; iconName: "org.afterglow.glow"',
     'text: "Open this folder in Dolphin"; iconName: "org.kde.dolphin"'),
    ("usr/lib/lumen/settings_sys.py", 'name = rel.get("PRETTY_NAME") or rel.get("NAME") or "Afterglow OS"',
     'info = json.loads(Path("/usr/share/afterglow/image-info.json").read_text())\n'
     '    name = f\'{info["name"]} {info["release"]} ({info["codename"]})\''),
    ("usr/lib/lumen/settings_sys.py", "ACCENTS = [\n", 'ACCENTS = [\n    {"name": "Dusk violet", "colour": "#a898dc"},\n'),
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
    for name in ("clips", "controllers", "downloads"):
        path = dest / f"usr/share/plasma/plasmoids/org.afterglow.{name}/contents/ui/main.qml"
        text, n = re.subn(r"\bblurEnabled: true", "visible: false", path.read_text())
        if not n:
            sys.exit(f"stage.py: no halo found in the {name} pill")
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
