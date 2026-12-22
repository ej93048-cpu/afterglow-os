"""Tests for Halflight OS, the CachyOS edition (cachyos/): updates from pacman, restore points, and the
files stage.py puts together.

    python3 -m unittest discover -s tests -v
"""
import importlib.util
import json
import re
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
        found = [str(p) for p, t in self.text() if "Afterglow" in t and p.name != "whats-new.md"]
        found += [str(p.relative_to(self.dest)) for p in self.dest.rglob("*Afterglow*")]
        self.assertEqual(found, [])

    def test_backends_are_in_place(self):
        for name in ("afterglow-updates/pacman_updates.py", "afterglow-storage/pacman_storage.py"):
            self.assertTrue((self.dest / "usr/lib" / name).is_file())
        self.assertEqual(json.loads((self.dest / "usr/share/afterglow/image-info.json").read_text())["base"], "cachyos")

    def test_admin_helpers_only_take_fixed_actions(self):
        for name in ("afterglow-updates-admin", "afterglow-storage-admin"):
            p = subprocess.run(["bash", self.dest / "usr/libexec" / name, "rm -rf /"], capture_output=True, text=True)
            self.assertEqual(p.returncode, 2, p.stderr)


if __name__ == "__main__":
    unittest.main()
