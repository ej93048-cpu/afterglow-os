"""Tests for Halflight OS, the CachyOS edition (cachyos/): updates from pacman, restore points, and the
files stage.py puts together.

    python3 -m unittest discover -s tests -v
"""
import importlib.machinery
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

    def test_eclipse_wallpaper_is_packaged(self):
        folder = self.dest / "usr/share/wallpapers/HalflightEclipse"
        metadata = json.loads((folder / "metadata.json").read_text())["KPlugin"]
        self.assertEqual(metadata["Id"], folder.name)
        self.assertEqual(metadata["Name"], "Halflight Eclipse")
        for name in ("images/3440x1440.jpg", "images/3840x2160.jpg", "screenshot.jpg"):
            image = (folder / "contents" / name).read_bytes()
            self.assertTrue(image.startswith(b"\xff\xd8") and image.endswith(b"\xff\xd9"), name)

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


class GameMode(unittest.TestCase):
    TOOL = ROOT / "cachyos/overlay/usr/libexec/halflight-game-mode"

    def setUp(self):
        loader = importlib.machinery.SourceFileLoader("game_mode", str(self.TOOL))
        self.gm = importlib.util.module_from_spec(importlib.util.spec_from_loader("game_mode", loader))
        with mock.patch.object(sys, "dont_write_bytecode", True):
            loader.exec_module(self.gm)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        (self.tmp / "1000").mkdir()
        self.lock = self.tmp / "1000/halflight-playing"
        self.gm.RUN = self.tmp

    def test_games_are_told_from_the_launchers_themselves(self):
        def find(*args, env=""):
            return self.gm.game_in(list(args), env)
        steam = "/home/me/.local/share/Steam/ubuntu12_32/"
        self.assertEqual(find(steam + "reaper", "SteamLaunch", "AppId=620", "--", "hl2.sh"), ("steam", "620"))
        self.assertEqual(find("python3", "/usr/share/lutris/bin/lutris-wrapper", "Braid", "0", "0", "wine"), ("lutris", "Braid"))
        self.assertEqual(find("lutris-wrapper: Braid"), ("lutris", "Braid"))
        self.assertEqual(find("legendary", env="A=1\0HEROIC_APP_NAME=Quail\0B=2"), ("heroic", "Quail"))
        for other in ([steam + "steam", "-silent"], [steam + "steamwebhelper"], ["lutris"], ["heroic"], [""],
                      ["grep", "SteamLaunch", "AppId=620"], ["vim", "lutris-wrapper"]):
            self.assertIsNone(find(*other, env="MY_HEROIC_APP_NAME=x"), other)

    def test_a_game_is_found_for_as_long_as_it_runs(self):
        proc = self.tmp / "proc"
        for pid, line in (("7", b"bash\0"), ("8", b"/steam/reaper\0SteamLaunch\0AppId=620\0--\0x\0")):
            (proc / pid).mkdir(parents=True)
            (proc / pid / "cmdline").write_bytes(line)
        processes = self.gm.Processes(proc)
        for _ in range(self.gm.SETTLED + 3):
            self.assertEqual(processes.games(), [("steam", "620")])
        shutil.rmtree(proc / "8")
        self.assertEqual(processes.games(), [])

    def hold(self, fail=False):
        log, bus = [], mock.Mock()
        bus.name_has_owner.return_value = True
        bus.get_name_owner.return_value = ":1.5"

        def take(method):
            if fail:
                raise ValueError("no Fast here")
            log.append("take")
            return len(log)
        return self.gm.Hold(bus, ("a.b", "/a"), "a.b", take, lambda m, cookie: log.append(f"give {cookie}")), bus, log

    def test_everything_is_held_while_playing_and_given_back(self):
        (power, _, _), (quiet, bus, log) = self.hold(fail=True), self.hold()
        mode = self.gm.GameMode([power, quiet], ValueError, self.lock)
        with mock.patch("builtins.print"):
            mode.start("Portal 2")
            self.assertEqual(self.gm.locked(self.lock), "Portal 2")
            self.assertTrue(self.gm.anyone_playing())
            mode.each("up")                                 # still held: not taken twice
            self.assertEqual(log, ["take"])
            bus.get_name_owner.return_value = ":1.9"        # plasmashell restarted
            mode.each("up")
            self.assertEqual(log, ["take", "take"])
            mode.stop()
        self.assertEqual(log, ["take", "take", "give 2"])
        self.assertFalse(self.gm.anyone_playing())

    def test_a_file_left_by_a_crash_or_a_trick_pauses_nothing(self):
        self.lock.write_text("Portal 2")
        self.assertFalse(self.gm.anyone_playing())
        self.lock.unlink()
        os.mkfifo(self.lock)
        self.assertFalse(self.gm.anyone_playing())

    def test_a_game_stops_an_update_and_it_starts_again_after(self):
        log = self.tmp / "log"
        command = ["/bin/sh", "-c", f'echo start >> {log}; [ "$(wc -l < {log})" = 1 ] && sleep 60; echo done >> {log}; exit 2']
        # nobody plays, then a game starts during the update, then it has ended
        with mock.patch.object(self.gm, "anyone_playing", side_effect=[False, True, False]):
            self.assertEqual(self.gm.run(command), 2)
        self.assertEqual(log.read_text().split(), ["start", "start", "done"])

    def test_on_unless_switched_off(self):
        self.gm.CONF = self.tmp / "config/game-mode.json"
        self.assertTrue(self.gm.switched_on())
        with mock.patch.object(self.gm.subprocess, "run"):
            self.gm.switch(False)
            self.assertFalse(self.gm.switched_on())
            self.gm.switch(True)
        self.assertTrue(self.gm.switched_on())

    def test_the_name_comes_from_steams_library(self):
        games = self.gm.library(str(ROOT / "system_files/usr/libexec/afterglow-recent-games"))
        games.STEAM_DIRS = [self.tmp / "steam"]
        (self.tmp / "steam/steamapps").mkdir(parents=True)
        (self.tmp / "disk/steamapps").mkdir(parents=True)
        (self.tmp / "steam/steamapps/libraryfolders.vdf").write_text(f'"0" {{ "path" "{self.tmp}/disk" }}')
        (self.tmp / "disk/steamapps/appmanifest_620.acf").write_text('"appid" "620"\n"name" "Portal 2"\n')
        with mock.patch.object(self.gm, "library", return_value=games):
            self.assertEqual(self.gm.title("steam", "620"), "Portal 2")
            self.assertEqual(self.gm.title("steam", "1"), "")


class GameDoctor(unittest.TestCase):
    TOOL = ROOT / "cachyos/overlay/usr/libexec/halflight-game-doctor"
    P10 = {"id": "proton_10", "name": "Proton 10", "version": "proton-10.0-3"}
    P11 = {"id": "proton_11", "name": "Proton 11", "version": "proton-11.0-1"}
    CONFIG = ('"InstallConfigStore"\n{\n\t"Software"\n\t{\n\t\t"Valve"\n\t\t{\n\t\t\t"Steam"\n\t\t\t{\n'
              '\t\t\t\t"Note"\t\t"a \\"{\\" in a value"\n'
              '\t\t\t\t"CompatToolMapping"\n\t\t\t\t{\n'
              '\t\t\t\t\t"0"\n\t\t\t\t\t{\n\t\t\t\t\t\t"name"\t\t"proton_11"\n\t\t\t\t\t}\n'
              '\t\t\t\t}\n\t\t\t\t"cip"\t\t"1"\n\t\t\t}\n\t\t}\n\t}\n}\n')

    def setUp(self):
        loader = importlib.machinery.SourceFileLoader("game_doctor", str(self.TOOL))
        self.gd = importlib.util.module_from_spec(importlib.util.spec_from_loader("game_doctor", loader))
        with mock.patch.object(sys, "dont_write_bytecode", True):
            loader.exec_module(self.gd)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "Steam"
        (self.root / "config").mkdir(parents=True)
        (self.root / "steamapps/shadercache/620").mkdir(parents=True)
        (self.root / "steamapps/shadercache/620/old").touch()
        self.config = self.root / "config/config.vdf"
        self.config.write_text(self.CONFIG)
        self.gd.HOME = Path(tmp.name)                   # no steam.pid here: Steam is closed
        self.gd.STATE = Path(tmp.name) / "state/game-doctor.json"
        self.note = {"title": "Saltmere", "root": str(self.root)}

    def ran(self, lasted, kind="", tool=None, at=1000000, **more):
        now = {"appid": "620", "at": at, "lasted": lasted, "tool": tool or self.P11, "driver": "mesa 1", "kind": kind,
               "detail": "", "full": False, "anti_cheat": "", **more}
        return self.gd.judge(self.note, now, self.root, [self.P11, self.P10])

    def test_a_proton_choice_is_changed_and_put_back_exactly(self):
        gd = self.gd
        self.assertIsNone(gd.set_mapping(self.root, "620", gd.choice("proton_10")))
        text = self.config.read_text()
        self.assertIn('"name"\t\t"proton_10"', gd.mapping(text, "620"))
        self.assertIn('"proton_11"', gd.mapping(text, "0"))
        before = gd.set_mapping(self.root, "620", gd.choice("proton_9"))
        gd.set_mapping(self.root, "620", before)
        self.assertEqual(self.config.read_text(), text)
        gd.set_mapping(self.root, "620", None)
        self.assertEqual(self.config.read_text(), self.CONFIG)

    def test_a_first_choice_and_a_strange_file(self):
        gd = self.gd
        bare = '"InstallConfigStore"\n{\n"Software"\n{\n"valve"\n{\n"Steam"\n{\n"cip" "1"\n}\n}\n}\n}\n'
        self.assertIn("proton_10", gd.mapping(gd.with_mapping(bare, "620", gd.choice("proton_10")), "620"))
        self.assertEqual(gd.with_mapping(gd.with_mapping(bare, "620", gd.choice("proton_10")), "620", None), bare)
        self.config.write_text('"Something" { "else" "1" }')
        with self.assertRaises(ValueError):
            gd.set_mapping(self.root, "620", gd.choice("proton_10"))
        self.assertEqual(self.config.read_text(), '"Something" { "else" "1" }')

    def test_protons_are_known_by_steams_names(self):
        for folder, ident in (("Proton 10.0", "proton_10"), ("Proton 9.0 (Beta)", "proton_9"), ("Proton 6.3", "proton_63"),
                              ("Proton 5.0", "proton_5"), ("Proton 5.13", "proton_513"), ("Proton - Experimental", "proton_experimental")):
            self.assertEqual(self.gd.tool_at(self.root / folder)["id"], ident)
        ge = self.root / "compatibilitytools.d/GE"
        ge.mkdir(parents=True)
        (ge / "proton").touch()
        (ge / "version").write_text("1700000000 GE-Proton11-1\n")
        (ge / "compatibilitytool.vdf").write_text('"compatibilitytools"\n{\n"compat_tools"\n{\n// "no"\n"GE-Proton11-1" // name\n{\n"install_path" "."\n"display_name" "GE 11"\n}\n}\n}')
        self.assertEqual(self.gd.tools(self.root, "/nonexistent"), [{"id": "GE-Proton11-1", "name": "GE 11", "version": "GE-Proton11-1"}])
        self.assertEqual(self.gd.tool_of(["reaper", "--", str(ge / "proton"), "waitforexitandrun", "x.exe"])["name"], "GE 11")
        self.assertIsNone(self.gd.tool_of(["reaper", "--", "/games/hl2.sh"]))
        self.assertEqual(self.gd.plain_name("proton-cachyos-11.0-20261204 (steam linux runtime)"), "Proton CachyOS 11")

    def test_quitting_is_not_a_crash(self):
        self.assertEqual(self.ran(3000), "")
        self.assertEqual(self.ran(60), "")
        self.assertNotIn("trouble", self.note)
        self.assertEqual(self.note["good"]["tool"], self.P11)

    def test_not_starting_takes_two_tries(self):
        self.assertEqual(self.ran(5), "")
        self.assertEqual(self.ran(5, at=1000000 + 3600), "")
        self.assertEqual(self.ran(5, at=1000000 + 3660), "crashed")
        self.assertEqual(self.note["trouble"]["title"], "Saltmere didn't start")

    def test_a_new_proton_that_crashes_goes_back_and_the_fix_stays(self):
        self.ran(3000, tool=self.P10)
        self.assertEqual(self.ran(40, "crash"), "crashed")
        t = self.note["trouble"]
        self.assertEqual((t["title"], t["why"], t["fix"]["id"]),
                         ("Saltmere stopped after 40 seconds", "It last ran well with Proton 10. Now it runs with Proton 11.", "proton:proton_10"))
        self.note["trial"] = {"change": self.gd.apply(self.note, "620", t["fix"]), "fix": t["fix"], "needs": 600}
        self.note.pop("trouble")
        self.assertEqual(self.ran(60, tool=self.P10), "")               # too short to tell
        self.assertEqual(self.ran(2000, tool=self.P10), "kept")
        self.assertIn("proton_10", self.gd.mapping(self.config.read_text(), "620"))

    def test_a_fix_that_does_not_help_is_undone_and_not_offered_again(self):
        self.ran(40, "crash")
        fix = self.note["trouble"]["fix"]
        self.assertEqual(fix["id"], "shaders")
        self.note["trial"] = {"change": self.gd.apply(self.note, "620", fix), "fix": fix, "needs": 600}
        self.assertFalse((self.root / "steamapps/shadercache/620").exists())
        self.ran(5)
        self.assertTrue((self.root / "steamapps/shadercache/620/old").exists())
        fix = self.note["trouble"]["fix"]
        self.assertEqual(fix["id"], "proton:proton_10")
        self.note["trial"] = {"change": self.gd.apply(self.note, "620", fix), "fix": fix, "needs": 600}
        self.ran(40, "crash", tool=self.P10)
        self.assertEqual(self.config.read_text(), self.CONFIG)
        self.assertIsNone(self.gd.next_fix({**self.note, "failed": ["shaders", "proton:proton_10"]},
                                           {"appid": "620", "tool": self.P11, "kind": "crash", "lasted": 40}, self.root, [self.P11, self.P10], 0))

    def test_the_proton_it_crashed_on_first_is_not_the_next_fix(self):
        (self.root / "steamapps/shadercache/620/old").unlink()
        (self.root / "steamapps/shadercache/620").rmdir()
        self.ran(3000, tool=self.P10)
        self.ran(40, "crash")
        fix = self.note["trouble"]["fix"]
        self.note["trial"] = {"change": self.gd.apply(self.note, "620", fix), "fix": fix, "needs": 600}
        self.ran(40, "crash", tool=self.P10)
        t = self.note["trouble"]
        self.assertIsNone(t["fix"])
        self.assertEqual(t["why"], "Going back to Proton 10 didn't help, so it's being undone. I have nothing else to try.")
        self.P11 = {**self.P11, "version": "proton-11.0-2"}             # an update gets a new chance
        self.assertEqual(self.fix_for(tool=self.P10), "proton:proton_11")

    def test_a_card_gives_its_button_and_only_one_stays(self):
        gd, bin_ = self.gd, self.root / "bin"
        bin_.mkdir()
        for name, does in (("notify-send", "echo 7; sleep 0.2; echo fix"), ("gdbus", f'echo "$*" >> {bin_}/closed')):
            (bin_ / name).write_text(f"#!/bin/sh\n{does}\n")
            (bin_ / name).chmod(0o755)
        gd.CARD = self.root / "card"
        gd.CARD.write_text("5")
        with mock.patch.dict(os.environ, PATH=f"{bin_}:{os.environ['PATH']}"):
            self.assertEqual(gd.card("Title", "Text", ("fix", "Fix")), "fix")
            self.assertTrue((bin_ / "closed").read_text().strip().endswith("CloseNotification 5"))
            self.assertFalse(gd.CARD.exists())
            (bin_ / "notify-send").write_text("#!/bin/sh\necho 8\n")
            self.assertEqual(gd.card("Going back", "Text", sub=True), "")
            self.assertEqual(gd.CARD.read_text(), "8")              # so the next card takes it away

    def test_while_steam_runs_undoing_waits(self):
        with mock.patch.object(self.gd, "steam_pid", return_value=1):
            self.gd.give_up(self.note, "620", {"id": "proton:proton_10", "before": None})
        self.assertIn("undo", self.note)
        self.gd.set_mapping(self.root, "620", self.gd.choice("proton_10"))
        self.gd.settle_all({"620": self.note})
        self.assertEqual(self.config.read_text(), self.CONFIG)
        self.assertNotIn("undo", self.note)

    def fix_for(self, **more):
        now = {"appid": "620", "tool": self.P11, "kind": "crash", "lasted": 40, **more}
        found = self.gd.next_fix(self.note, now, self.root, [self.P11, self.P10], more.get("today", 0))
        return found and found["id"]

    def test_what_is_never_done(self):
        self.assertEqual(self.fix_for(), "shaders")
        self.assertIsNone(self.fix_for(tool=None))                      # a Linux game isn't moved to Proton
        self.assertIsNone(self.fix_for(anti_cheat="BattlEye"))
        self.assertIsNone(self.fix_for(full=True))
        self.assertIsNone(self.fix_for(kind="memory"))
        self.note["failed"] = ["shaders"]
        self.assertEqual(self.fix_for(), "proton:proton_10")
        self.assertIsNone(self.fix_for(today=3))                        # Denuvo counts Proton changes

    def test_traces_of_a_crash(self):
        gd = self.gd
        (self.root / "logs").mkdir()
        out = self.root / "logs/console-linux.txt"
        out.write_text("wine: Unhandled page fault on read access to 0\n")
        offset = out.stat().st_size
        self.assertIsNone(gd.from_output(self.root, offset))            # an earlier game's
        with out.open("a") as f:
            f.write("info: fine\nerr: DxvkSubmissionQueue: VK_ERROR_DEVICE_LOST\n")
        self.assertEqual(gd.from_output(self.root, offset)[0], "gpu")
        self.assertEqual(gd.from_output(self.root, 0)[0], "gpu")
        self.assertEqual(gd.from_kernel(0, "NVRM: Xid (PCI:0000:01:00): 109, pid=1")[0], "gpu")
        self.assertIsNone(gd.from_kernel(0, "usb 1-1: new device"))
        dump = {"uid": os.getuid(), "exe": "/home/me/.local/share/Steam/steamapps/common/Saltmere/game"}
        self.assertEqual(gd.from_core_dumps(0, json.dumps([dump]))[0], "crash")
        self.assertIsNone(gd.from_core_dumps(0, json.dumps([{**dump, "exe": "/home/me/.local/share/Steam/ubuntu12_32/steam"}])))
        self.assertIsNone(gd.from_core_dumps(0, "No coredumps found."))
        crashes = self.root / "steamapps/compatdata/620/pfx/drive_c/users/steamuser/AppData/Local/Salt/Saved/Crashes/UECC-1"
        crashes.mkdir(parents=True)
        (crashes / "CrashReportClient.ini").write_text("x")
        self.assertIsNone(gd.from_crash_files(self.root, "620", 0))
        (crashes / "UE4Minidump.dmp").write_text("x")
        self.assertEqual(gd.from_crash_files(self.root, "620", 0)[0], "crash")
        self.assertIsNone(gd.from_crash_files(self.root, "620", (crashes / "UE4Minidump.dmp").stat().st_mtime + 5))

    def test_steams_log_finds_games_that_ended_at_once(self):
        mode = GameMode("setUp"); mode.setUp(); self.addCleanup(mode.doCleanups)
        logs = self.root / "logs"
        logs.mkdir()
        doctor, followed = mode.gm.Doctor([logs]), []
        doctor.follow = lambda *a: followed.append(a[:2] + a[3:])
        (logs / "console-linux.txt").write_text("12345")
        log = logs / "gameprocess_log.txt"
        line = '[2026-12-24 10:00:00] AppID {} adding PID {} as a tracked process{}\n'
        reaper = ' "/home/me/.local/share/Steam/ubuntu12_32/reaper SteamLaunch AppId=620 -- /home/me'
        log.write_text(line.format(620, 1, reaper))
        doctor.look([])
        self.assertEqual(followed, [])                                  # from before
        with log.open("a") as f:
            f.write(line.format(620, 41, reaper) + line.format(620, 42, "") + "[x] AppID 620 no longer tracking PID 41, exit code 0\n")
        doctor.look([])
        doctor.look([("620", 41), ("400", 50)])
        self.assertEqual(followed, [("620", 41, 5), ("400", 50, 5)])


if __name__ == "__main__":
    unittest.main()
