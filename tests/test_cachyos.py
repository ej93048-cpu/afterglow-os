"""Tests for Halflight OS, the CachyOS edition (cachyos/): updates from pacman, restore points, and the
files stage.py puts together.

    python3 -m unittest discover -s tests -v
"""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
OVERLAY = ROOT / "cachyos/overlay/usr/lib"


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


up = load("pacman_updates", OVERLAY / "afterglow-updates/pacman_updates.py")
storage = load("pacman_storage", OVERLAY / "afterglow-storage/pacman_storage.py")
UPDATES = "linux-cachyos 6.18.1-1 -> 6.18.2-1\nmesa 1:26.0-1 -> 1:26.1-1\n"
SNAPSHOTS = json.dumps({"root": [
    {"number": 0, "date": "", "description": "current", "cleanup": ""},
    {"number": 4, "date": "2026-12-20 09:12:00", "description": "Before system update", "cleanup": "number"},
    {"number": 7, "date": "2026-12-22 18:40:05", "description": "Before system update", "cleanup": "number"},
    {"number": 5, "date": "2026-12-21 10:00:00", "description": "mine", "cleanup": ""},
    {"number": 2, "date": "2026-12-01 10:00:00", "description": "old", "cleanup": "number"}]})


class Check(unittest.TestCase):
    def check(self, *replies):
        with mock.patch.object(up, "run", side_effect=replies):
            return up.check_system()

    def test_updates_with_size(self):
        self.assertEqual(self.check((0, UPDATES, ""), (0, "400000000\n86000000\n", "")),
                         ("update (2 packages, 486 MB)", ""))

    def test_size_is_optional(self):
        self.assertEqual(self.check((0, UPDATES, ""), (1, "", "x"))[0], "update (2 packages)")

    def test_nothing_to_update(self):
        self.assertEqual(self.check((2, "", "")), ("", ""))

    def test_no_network_is_an_error_not_up_to_date(self):
        text, error = self.check((1, "", "==> ERROR: Cannot fetch updates"))
        self.assertEqual(text, "")
        self.assertIn("Cannot fetch updates", error)


class RestorePoints(unittest.TestCase):
    def test_newest_first_without_the_running_system(self):
        self.assertEqual([p["number"] for p in up.restore_points(SNAPSHOTS)], [7, 5, 4, 2])

    def test_unreadable_list_is_empty(self):
        self.assertEqual(up.restore_points("No permissions."), [])

    def test_hidden_without_a_restore_tool(self):
        with mock.patch.object(up.shutil, "which", return_value=None):
            self.assertEqual(up.newest_restore_point(), "")

    def test_storage_keeps_the_newest_two_and_handmade_ones(self):
        self.assertEqual(storage.old_snapshots(storage.snapshots(SNAPSHOTS)), [2])


class WhatsNew(unittest.TestCase):
    def card(self, seen, now):
        with mock.patch.object(up, "release", return_value=now):
            return up.whats_new(seen, Path("/nonexistent"), lambda *a: [])

    def test_only_when_the_release_changes(self):
        self.assertIsNone(self.card("27.04", "27.04"))
        self.assertIsNone(self.card("", "27.04"))
        self.assertFalse(self.card("27.04", "27.04.1")["rolled_back"])
        self.assertTrue(self.card("27.04.10", "27.04.9")["rolled_back"])


class Stage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.dest = Path(cls.tmp.name)
        subprocess.run([sys.executable, "-I", ROOT / "cachyos/stage.py", ROOT, cls.dest], check=True)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def text(self):
        for path in self.dest.rglob("*"):
            if path.is_file() and not path.is_symlink():
                try:
                    yield path.relative_to(self.dest), path.read_text()
                except UnicodeDecodeError:
                    pass

    def test_nothing_calls_a_program_that_was_left_out(self):
        gone = re.compile(r"afterglow-goodbye|afterglow-power\b|afterglow-glow-places|afterglow-update-source\.service"
                          r"|org\.afterglow\.living\"\)|/usr/bin/ember")
        allowed = {"usr/lib/afterglow-updates/updateserver.py"}
        found = [f"{p}: {m.group()}" for p, t in self.text() if str(p) not in allowed for m in [gone.search(t)] if m]
        self.assertEqual(found, [])

    def test_taskbar_only_uses_widgets_that_ship(self):
        layout = next(self.dest.rglob("org.kde.plasma.desktop-layout.js")).read_text()
        for widget in re.findall(r'addWidget\("(org\.afterglow\.[^"]+)"', layout):
            self.assertTrue((self.dest / "usr/share/plasma/plasmoids" / widget).is_dir(), widget)

    def test_the_old_name_is_gone_from_what_people_see(self):
        found = [str(p) for p, t in self.text() if "Afterglow" in t and p.name not in ("whats-new.md", "afterglow-first-login")]
        found += [str(p.relative_to(self.dest)) for p in self.dest.rglob("*Afterglow*")]
        self.assertEqual(found, [])

    def test_backends_are_in_place(self):
        for name in ("afterglow-updates/pacman_updates.py", "afterglow-storage/pacman_storage.py"):
            self.assertTrue((self.dest / "usr/lib" / name).is_file())
        self.assertEqual(json.loads((self.dest / "usr/share/afterglow/image-info.json").read_text())["base"], "cachyos")

    @unittest.skipUnless(shutil.which("rsync"), "needs rsync")
    def test_a_backup_made_on_afterglow_restores(self):
        """The image-based OS's backup code makes it, Halflight's puts it back."""
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            old, new, drive = tmp / "old", tmp / "new", tmp / "drive"
            for folder in (old / "Documents", old / ".config/afterglow", new, drive):
                folder.mkdir(parents=True)
            (old / "Documents/notes.txt").write_text("v1")
            (old / ".config/afterglow/servers.json").write_text('{"servers": []}')
            with mock.patch.dict(os.environ, {"XDG_STATE_HOME": str(tmp / "state"), "XDG_CONFIG_HOME": str(tmp / "conf")}):
                before = load("backup_before", ROOT / "system_files/usr/lib/afterglow-backup/core.py")
                after = load("backup_after", self.dest / "usr/lib/afterglow-backup/core.py")
            ok, message = before.backup(dict(before.DEFAULTS, destination=str(drive)), home=old, name="pc-me")
            self.assertTrue(ok, message)
            found = after.find_backups(str(drive))[0]
            self.assertEqual(len(found), 1)
            result = after.restore(found[0]["path"], ["files", "settings"], home=new)
            self.assertTrue(result[0], result)
            self.assertEqual((new / "Documents/notes.txt").read_text(), "v1")
            self.assertTrue((new / ".config/afterglow/servers.json").exists())

    def first_login(self, scheme, panels="", look="org.afterglow.desktop"):
        """Commands afterglow-first-login runs, with KDE's tools faked."""
        with tempfile.TemporaryDirectory() as tmp:
            home, tools = Path(tmp) / "home", Path(tmp) / "bin"
            (home / ".config/afterglow").mkdir(parents=True); tools.mkdir()
            (home / ".config/afterglow/dusk-applied").touch()
            (home / ".config/plasma-org.kde.plasma.desktop-appletsrc").write_text(panels)
            log = Path(tmp) / "log"; log.touch()
            for name, body in (("kreadconfig6", f'case "$*" in *ColorScheme*) echo "{scheme}";; '
                                f'*AccentColor*) echo 139,92,246;; *) echo "{look}";; esac'),
                               ("plasma-apply-lookandfeel", f'echo look "$@" >> {log}'),
                               ("kwriteconfig6", f'echo write "$@" >> {log}')):
                (tools / name).write_text(f"#!/bin/sh\n{body}\n"); (tools / name).chmod(0o755)
            subprocess.run(["bash", self.dest / "usr/libexec/afterglow-first-login"], capture_output=True,
                           env={"HOME": str(home), "PATH": f"{tools}:/usr/bin:/bin"})
            return log.read_text()

    def test_restored_afterglow_desktop_becomes_halflight(self):
        self.assertIn("look --apply org.afterglow.desktop", self.first_login("Afterglow"))
        self.assertIn("AccentColor --delete", self.first_login("Afterglow"))
        self.assertIn("look", self.first_login("HalflightDusk", "[1]\nplugin=org.afterglow.welcome\n"))

    def test_a_desktop_that_is_set_up_is_left_alone(self):
        self.assertEqual(self.first_login("HalflightDusk", "[1]\nplugin=org.afterglow.launcher\n"), "")
        self.assertEqual(self.first_login("BreezeDark", look="org.kde.breezedark.desktop"), "")

    def test_admin_helpers_only_take_fixed_actions(self):
        for name in ("afterglow-updates-admin", "afterglow-storage-admin"):
            p = subprocess.run(["bash", self.dest / "usr/libexec" / name, "rm -rf /"], capture_output=True, text=True)
            self.assertEqual(p.returncode, 2, p.stderr)


class Taskbar(unittest.TestCase):
    """The plain taskbar of the first release gets Start and the apps in the middle, once."""
    TOOL = ROOT / "cachyos/overlay/usr/libexec/halflight-taskbar"
    OLD = ["org.afterglow.launcher", "org.kde.plasma.icontasks", "org.kde.plasma.panelspacer",
           "org.afterglow.controllers", "org.afterglow.downloads", "org.afterglow.clips",
           "org.afterglow.quicksettings", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock"]

    def setUp(self):
        self.home = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.home)
        (self.home / "config").mkdir()

    def file(self, name):
        return self.home / "config" / name

    def layout(self, plugins, pins="", location="4"):
        text = ("[ActionPlugins][0]\nMiddleButton;NoModifier=org.kde.paste\n\n"
                f"[Containments][2]\nlocation={location}\nplugin=org.kde.panel\n\n")
        for i, plugin in enumerate(plugins, 3):
            text += f"[Containments][2][Applets][{i}]\nimmutability=1\nplugin={plugin}\n\n"
        text += f"[Containments][2][Applets][4][Configuration][General]\nlaunchers={pins}\n\n" if pins else ""
        text += "[Containments][2][Applets][11][Configuration][Appearance]\nfontFamily=Geist\ndateDisplayFormat=1\ndateFormat[$i]=isoDate\n"
        text += ("\n[Containments][2][Applets][10][Configuration][General]\nextraItems=org.kde.plasma.clipboard,"
                 "org.kde.plasma.notifications\nknownItems=org.kde.plasma.clipboard,org.kde.plasma.notifications\n")
        self.file("plasma-org.kde.plasma.desktop-appletsrc").write_text(text)
        self.file("plasmashellrc").write_text("[PlasmaViews][Panel 2]\nfloating=0\npanelOpacity=1\n\n"
                                              "[PlasmaViews][Panel 2][Defaults]\nthickness=44\n")
        return text

    def run_tool(self):
        env = {**os.environ, "XDG_CONFIG_HOME": str(self.home / "config"), "XDG_STATE_HOME": str(self.home / "state")}
        subprocess.run([sys.executable, self.TOOL], env=env, check=True)
        return self.file("plasma-org.kde.plasma.desktop-appletsrc").read_text()

    def test_the_first_taskbar_is_centred(self):
        self.layout(self.OLD)
        text = self.run_tool()
        plugins = dict(re.findall(r"\[Applets\]\[(\d+)\]\n(?:immutability=1\n)?plugin=(\S+)", text))
        order = [plugins[i] for i in re.search(r"^AppletOrder=(.*)$", text, re.M)[1].split(";")]
        start, tasks, spacer, *pills, settings, tray, clock = self.OLD
        self.assertEqual(order, ["org.afterglow.nowplaying", spacer, start, tasks, spacer, *pills, tray, settings, clock,
                                 "org.afterglow.notifications"])
        self.assertIn("[Shortcuts]\nglobal=Meta+C\n", text)
        self.assertIn("[Shortcuts]\nglobal=Meta+N\n", text)
        self.assertIn("extraItems=org.kde.plasma.clipboard\n", text)
        self.assertIn("knownItems=org.kde.plasma.clipboard,org.kde.plasma.notifications\n", text)
        self.assertEqual(text.count("panelspacer"), 2)
        self.assertIn("dateDisplayFormat=2\n", text)
        self.assertIn("com.discordapp.Discord", text)
        self.assertIn("dateFormat[$i]=isoDate\n", text)
        self.assertIn("MiddleButton;NoModifier=org.kde.paste\n", text)
        views = self.file("plasmashellrc").read_text()
        self.assertIn("panelOpacity=2\n", views)
        self.assertIn("thickness=48\n", views)
        self.assertEqual(self.file("plasmarc").read_text().strip(), "[Theme]\nname=halflight")
        # Changing the taskbar later is the person's choice: it isn't changed back.
        old = self.layout(self.OLD)
        self.assertEqual(self.run_tool(), old)

    def test_pins_someone_chose_stay(self):
        self.layout(self.OLD, pins="applications:steam.desktop,applications:org.gimp.GIMP.desktop")
        self.assertIn("launchers=applications:steam.desktop,applications:org.gimp.GIMP.desktop\n", self.run_tool())

    def test_other_taskbars_are_left_alone(self):
        for plugins, location in (([*self.OLD, "org.kde.plasma.weather"], "4"), (self.OLD, "3"), (self.OLD[1:], "4")):
            shutil.rmtree(self.home / "state", ignore_errors=True)
            old = self.layout(plugins, location=location)
            self.assertEqual(self.run_tool(), old)


class ShowFps(unittest.TestCase):
    TOOL = ROOT / "cachyos/overlay/usr/libexec/halflight-fps"

    def test_a_running_game_sees_the_change_and_own_settings_stay(self):
        with tempfile.TemporaryDirectory() as home:
            env = {"PATH": "/nonexistent", "XDG_CONFIG_HOME": home, "MANGOHUD": "1"}
            # systemctl isn't found with this PATH: a stand-in, so the test changes nothing here.
            (Path(home) / "systemctl").symlink_to("/bin/true")
            env["PATH"] = home

            def fps(*args):
                return subprocess.run([sys.executable, self.TOOL, *args], env=env, check=True,
                                      capture_output=True, text=True).stdout
            self.assertEqual(json.loads(fps("status")), {"on": False, "ready": True})
            conf = Path(home) / "MangoHud/MangoHud.conf"
            conf.parent.mkdir()
            conf.write_text("position=top-right\n")
            file = conf.stat().st_ino
            fps("on")
            self.assertTrue(json.loads(fps("status"))["on"])
            self.assertEqual(conf.read_text(), "position=top-right\n")
            fps("off")
            self.assertFalse(json.loads(fps("status"))["on"])
            self.assertIn("no_display", conf.read_text())
            fps("on")
            self.assertEqual((conf.read_text(), conf.stat().st_ino), ("position=top-right\n", file))


if __name__ == "__main__":
    unittest.main()
