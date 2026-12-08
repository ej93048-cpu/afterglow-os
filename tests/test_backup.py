"""Tests for Afterglow Backup's core: a real backup and restore with rsync between
made-up homes and a folder standing in for a USB drive.

    python3 -m unittest tests/test_backup.py      (needs rsync)
"""
import importlib.util
import json
import os
import shutil
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
TMP = tempfile.TemporaryDirectory()
os.environ["AFTERGLOW_BACKUP_HOME"] = str(Path(TMP.name) / "home")
os.environ["XDG_CONFIG_HOME"] = str(Path(TMP.name) / "home/.config")
os.environ["XDG_STATE_HOME"] = str(Path(TMP.name) / "state")
spec = importlib.util.spec_from_file_location("backup_core", REPO / "system_files/usr/lib/afterglow-backup/core.py")
core = importlib.util.module_from_spec(spec)
spec.loader.exec_module(core)


def write(path, text="hello"):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


@unittest.skipUnless(shutil.which("rsync"), "needs rsync")
class BackupTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(TMP.name) / self.id().rsplit(".", 1)[-1]
        self.home = self.root / "home"
        self.drive = self.root / "media/me/USB"
        self.drive.mkdir(parents=True)
        h = self.home
        write(h / "Documents/notes.txt", "v1")
        write(h / "Pictures/cat.png", "meow")
        write(h / "Videos/big.mkv", "film")
        write(h / ".config/kdeglobals", "[General]\nAccentColor=139,92,246\n")
        write(h / ".config/BraveSoftware/Brave-Browser/Default/Cache/junk", "cache")
        write(h / ".config/kwinoutputconfig.json", "{}")
        write(h / ".local/share/konsole/Afterglow.profile", "[General]")
        write(h / ".var/app/org.prismlauncher.PrismLauncher/config/prism.cfg", "x")
        steam = h / ".local/share/Steam"
        write(steam / "userdata/123/620/remote/save.sav", "portal")
        write(steam / "steamapps/compatdata/1091500/pfx/drive_c/users/steamuser/Saved Games/CD Projekt Red/save1", "v")
        write(steam / "steamapps/compatdata/1091500/pfx/drive_c/users/steamuser/AppData/Local/D3DSCache/x", "cache")
        write(steam / "steamapps/compatdata/999/pfx/system.reg", "no saves here")
        write(h / "Games/Heroic/Prefixes/Hades/pfx/drive_c/users/olduser/Documents/Saved Games/Hades/Profile1.sav", "h")
        self.conf = dict(core.DEFAULTS, destination=str(self.drive))
        self.machine = "pc-olduser"
        self.backup_dir = self.drive / "afterglow-backup" / self.machine

    def back_up(self, conf=None):
        return core.backup(conf or self.conf, home=self.home, name=self.machine)

    def test_backup_contents(self):
        ok, msg = self.back_up()
        self.assertTrue(ok, msg)
        b = self.backup_dir
        self.assertEqual((b / "files/Documents/notes.txt").read_text(), "v1")
        self.assertTrue((b / "files/Videos/big.mkv").exists())
        self.assertTrue((b / "saves/steam-userdata/123/620/remote/save.sav").exists())
        proton = b / "saves/proton/1091500/steamuser"
        self.assertTrue((proton / "Saved Games/CD Projekt Red/save1").exists())
        self.assertFalse((proton / "AppData/Local/D3DSCache").exists())
        self.assertFalse((b / "saves/proton/999").exists())
        self.assertTrue((b / "saves/heroic/Hades/olduser/Documents/Saved Games/Hades/Profile1.sav").exists())
        self.assertTrue((b / "settings/config/kdeglobals").exists())
        self.assertFalse((b / "settings/config/BraveSoftware/Brave-Browser/Default/Cache").exists())
        self.assertFalse((b / "settings/config/kwinoutputconfig.json").exists())
        self.assertTrue((b / "settings/local-share/konsole/Afterglow.profile").exists())
        self.assertTrue((b / "settings/flatpak/org.prismlauncher.PrismLauncher/prism.cfg").exists())
        manifest = json.loads((b / "manifest.json").read_text())
        self.assertEqual(manifest["format"], 1)
        self.assertEqual(manifest["sections"], ["files", "saves", "settings"])
        self.assertTrue(manifest["complete"])

    def test_previous_versions_and_pruning(self):
        self.assertTrue(self.back_up()[0])
        time.sleep(1.1)        # a new previous/<stamp>, and a new mtime for rsync's quick check
        write(self.home / "Documents/notes.txt", "v2")
        (self.home / "Pictures/cat.png").unlink()
        conf = dict(self.conf, folders=["Documents", "Pictures"], settings=False)
        self.assertTrue(self.back_up(conf)[0])
        b = self.backup_dir
        self.assertEqual((b / "files/Documents/notes.txt").read_text(), "v2")
        self.assertFalse((b / "files/Pictures/cat.png").exists())
        prev = list((b / "previous").iterdir())
        self.assertEqual(len(prev), 1)
        self.assertEqual((prev[0] / "files/Documents/notes.txt").read_text(), "v1")
        self.assertTrue((prev[0] / "files/Pictures/cat.png").exists())
        # Folders and sections turned off are gone from the mirror.
        self.assertFalse((b / "files/Videos").exists())
        self.assertFalse((b / "settings").exists())
        self.assertTrue((b / "saves").exists())

    def test_keeps_last_few_previous(self):
        prev = self.backup_dir / "previous"
        for i in range(core.KEEP_PREVIOUS + 3):
            (prev / f"2026-01-0{i + 1}-000000").mkdir(parents=True)
        self.assertTrue(self.back_up()[0])
        left = sorted(p.name for p in prev.iterdir())
        self.assertEqual(len(left), core.KEEP_PREVIOUS)
        self.assertEqual(left[-1], f"2026-01-0{core.KEEP_PREVIOUS + 3}-000000")

    def test_find_and_restore_on_fresh_install(self):
        self.assertTrue(self.back_up()[0])
        found, err = core.find_backups(str(self.drive))
        self.assertEqual(err, "")
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0]["path"], str(self.backup_dir))
        # Picking the machine's own folder works too.
        self.assertEqual(len(core.find_backups(str(self.backup_dir))[0]), 1)

        fresh = self.root / "fresh"
        write(fresh / "Documents/keep-me.txt", "mine")
        os.environ["USER"] = "newuser"
        ok, msg = core.restore(str(self.backup_dir), ["files", "saves", "settings"], home=fresh, old_user="olduser")
        self.assertTrue(ok, msg)
        self.assertEqual((fresh / "Documents/notes.txt").read_text(), "v1")
        self.assertTrue((fresh / "Documents/keep-me.txt").exists())      # never deletes
        self.assertTrue((fresh / ".local/share/Steam/userdata/123/620/remote/save.sav").exists())
        self.assertTrue((fresh / ".local/share/Steam/steamapps/compatdata/1091500/pfx/drive_c/users/steamuser/"
                                 "Saved Games/CD Projekt Red/save1").exists())
        # Wine's user folder follows the new Linux user name.
        self.assertTrue((fresh / "Games/Heroic/Prefixes/Hades/pfx/drive_c/users/newuser/Documents/Saved Games/"
                                 "Hades/Profile1.sav").exists())
        self.assertTrue((fresh / ".config/kdeglobals").exists())
        self.assertTrue((fresh / ".var/app/org.prismlauncher.PrismLauncher/config/prism.cfg").exists())

    def test_destination_checks(self):
        self.assertIn("outside your home", core.Destination(str(self.home / "Backups")).problem(self.home))
        self.assertEqual(core.Destination(str(self.drive)).problem(self.home), "")
        self.assertIn("Choose", core.Destination("").problem(self.home))
        d = core.Destination("me@nas.local:/tank/backups/")
        self.assertTrue(d.remote)
        self.assertEqual((d.login, d.path), ("me@nas.local", "/tank/backups"))
        self.assertEqual(d.target("/tank/x"), "me@nas.local:/tank/x")
        self.assertIn("..", core.Destination("nas:/tank/../etc").problem(self.home))
        self.assertFalse(core.Destination(str(self.root / "unplugged")).available())

    def test_unplugged_drive(self):
        conf = dict(self.conf, destination=str(self.root / "media/me/Gone"))
        ok, msg = self.back_up(conf)
        self.assertFalse(ok)
        self.assertIn("plugged in", msg)

    def test_due(self):
        now = 1_000_000_000
        c = dict(core.DEFAULTS, destination="/run/media/me/USB", schedule="daily")
        self.assertTrue(core.due(dict(c, last_ok=0), now))
        self.assertFalse(core.due(dict(c, last_ok=now - 3600), now))
        self.assertTrue(core.due(dict(c, last_ok=now - 25 * 3600), now))
        self.assertFalse(core.due(dict(c, last_ok=now - 25 * 3600, last_try=now - 600), now))   # just failed
        self.assertFalse(core.due(dict(c, schedule="off"), now))
        self.assertFalse(core.due(dict(c, destination=""), now))
        self.assertFalse(core.due(dict(c, schedule="weekly", last_ok=now - 3 * 86400), now))

    def test_drives(self):
        self.assertTrue(self.back_up()[0])
        os.environ["USER"] = "me"
        ds = core.drives(self.root / "media")
        self.assertEqual([d["name"] for d in ds], ["USB"])
        self.assertEqual(len(ds[0]["backups"]), 1)

    def test_missing_apps(self):
        apps = [{"id": "com.brave.Browser", "origin": "flathub", "installation": "system"},
                {"id": "org.prismlauncher.PrismLauncher", "origin": "flathub", "installation": "user"}]
        missing = core.missing_apps(apps, installed=[{"id": "com.brave.Browser"}])
        self.assertEqual([a["id"] for a in missing], ["org.prismlauncher.PrismLauncher"])
        self.assertEqual(core._group(missing), {("user", "flathub"): ["org.prismlauncher.PrismLauncher"]})


if __name__ == "__main__":
    unittest.main()
