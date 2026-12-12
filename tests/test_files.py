"""Tests for Afterglow Files' core, against a made-up home.

    python3 -m unittest tests/test_files.py
"""
import importlib.util
import json
import os
import sqlite3
import tempfile
import time
import unittest
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("files_core", REPO / "system_files/usr/lib/afterglow-files/core.py")
core = importlib.util.module_from_spec(spec)
spec.loader.exec_module(core)


def write(path, text="x" * 5000):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    return path


class FilesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = Path(self.tmp.name) / "home"
        self.home.mkdir()
        os.environ["XDG_DATA_HOME"] = str(self.home / ".local/share")

    def tearDown(self):
        os.environ.pop("XDG_DATA_HOME", None)
        self.tmp.cleanup()

    # ---- text
    def test_when(self):
        now = datetime(2026, 12, 12, 21, 0).timestamp()
        self.assertEqual(core.when(datetime(2026, 12, 12, 18, 40).timestamp(), now), "Today, 18:40")
        self.assertEqual(core.when(datetime(2026, 12, 11, 22, 14).timestamp(), now), "Yesterday, 22:14")
        self.assertEqual(core.when(datetime(2026, 12, 9, 9, 0).timestamp(), now), "9 Dec")
        self.assertEqual(core.when(datetime(2024, 3, 1, 9, 0).timestamp(), now), "1 Mar 2024")

    def test_kinds(self):
        self.assertEqual(core.kind_of("Mods", True)[0], "folder")
        self.assertEqual(core.kind_of("clip.mp4")[0], "video")
        self.assertEqual(core.kind_of("dusk.PNG")[0], "image")
        self.assertEqual(core.kind_of("backup.tar.zst")[0], "archive")
        self.assertEqual(core.kind_of("setup.exe")[1], "Windows program")
        self.assertEqual(core.kind_of("README")[1], "File")

    # ---- folders
    def test_list_sorts_folders_first_naturally_and_hides_dot_files(self):
        d = self.home / "Downloads"
        for n in ("clip 10.mp4", "clip 2.mp4", "Zeta", ".hidden"):
            (d / n).mkdir(parents=True) if n == "Zeta" else write(d / n)
        names = [e["name"] for e in core.list_dir(d)]
        self.assertEqual(names, ["Zeta", "clip 2.mp4", "clip 10.mp4"])
        self.assertIn(".hidden", [e["name"] for e in core.list_dir(d, hidden=True)])
        write(d / "clip 2.mp4", "x" * 10)
        self.assertEqual([e["name"] for e in core.list_dir(d, by="size")], ["Zeta", "clip 10.mp4", "clip 2.mp4"])

    def test_broken_link_still_listed(self):
        (self.home / "gone").symlink_to(self.home / "nowhere")
        e = core.list_dir(self.home)[0]
        self.assertTrue(e["link"])
        self.assertFalse(e["dir"])

    def test_crumbs(self):
        self.assertEqual([c["name"] for c in core.crumbs(self.home / "Games/Mods", self.home)], ["Home", "Games", "Mods"])
        self.assertEqual([c["name"] for c in core.crumbs("/mnt/build", self.home)], ["Computer", "mnt", "build"])

    def test_places_follow_user_dirs(self):
        write(self.home / ".config/user-dirs.dirs", 'XDG_DOWNLOAD_DIR="$HOME/Téléchargements"\n')
        (self.home / "Téléchargements").mkdir()
        (self.home / "Videos/Clips").mkdir(parents=True)
        names = [p["name"] for p in core.places(self.home)]
        self.assertEqual(names, ["Home", "Téléchargements", "Videos", "Games", "Clips", "Trash"])

    def test_mounts_and_drive_labels(self):
        info = write(Path(self.tmp.name) / "mountinfo",
                     "1 0 0:1 / / rw - overlay overlay rw\n"
                     "2 1 8:1 / /sysroot rw - btrfs /dev/nvme0n1p3 rw\n"
                     "3 1 8:2 / /boot rw - ext4 /dev/nvme0n1p2 rw\n"
                     "4 1 8:17 / /mnt/build rw - ext4 /dev/sda1 rw\n"
                     "5 1 8:33 / /run/media/ed/MY\\040USB rw - exfat /dev/sdb1 rw\n"
                     "6 1 0:5 / /proc rw - proc proc rw\n")
        points = [m[0] for m in core.mounts(info)]
        self.assertEqual(points, ["/sysroot", "/boot", "/mnt/build", "/run/media/ed/MY USB"])
        self.assertEqual(core.drive_label("/run/media/ed/MY USB"), "MY USB")
        self.assertEqual(core.drive_label("/mnt/build"), "build")
        ds = core.drives(self.home, info)
        self.assertEqual(ds[0]["name"], "System")    # the rest don't exist in the test

    # ---- games
    def test_games_from_steam_heroic_and_lutris(self):
        lib = self.home / ".local/share/Steam/steamapps"
        write(lib / "libraryfolders.vdf", '"libraryfolders"\n{\n}\n')
        write(lib / "appmanifest_620.acf", '"AppState"\n{\n "appid" "620"\n "name" "Portal 2"\n "installdir" "Portal 2"\n "SizeOnDisk" "12000000000"\n}\n')
        write(lib / "appmanifest_1493710.acf", '"AppState"\n{\n "appid" "1493710"\n "name" "Proton Experimental"\n}\n')
        write(lib / "appmanifest_1091500.acf", '"AppState"\n{\n "appid" "1091500"\n "name" "Cyberpunk 2077"\n "installdir" "Cyberpunk 2077"\n "SizeOnDisk" "70000000000"\n}\n')
        write(lib / "compatdata/1091500/config_info", "GE-Proton9-27\n/path\n")
        write(lib / "shadercache/1091500/cache.foz")
        write(lib.parent / "appcache/librarycache/1091500/header.jpg")
        heroic = self.home / ".config/heroic/legendaryConfig/legendary"
        write(heroic / "installed.json", json.dumps({"Fortnite": {"title": "Some Epic Game", "install_path": str(self.home / "Games/Epic"), "install_size": 5000, "platform": "Windows", "app_name": "x"}}))
        (self.home / "Games/Epic").mkdir(parents=True)
        db = self.home / ".local/share/lutris/pga.db"
        db.parent.mkdir(parents=True)
        con = sqlite3.connect(db)
        con.execute("CREATE TABLE games (name TEXT, slug TEXT, runner TEXT, directory TEXT, installed INTEGER)")
        con.execute("INSERT INTO games VALUES ('Retro', 'retro', 'wine', ?, 1)", (str(self.home / "Games/Retro"),))
        con.execute("INSERT INTO games VALUES ('Gone', 'gone', 'wine', '/x', 0)")
        con.commit()
        con.close()
        got = {g["name"]: g for g in core.games(self.home)}
        self.assertEqual(set(got), {"Portal 2", "Cyberpunk 2077", "Some Epic Game", "Retro"})
        self.assertEqual(list(got)[0], "Cyberpunk 2077")        # biggest first
        self.assertEqual(got["Cyberpunk 2077"]["runner"], "GE-Proton9-27")
        self.assertGreater(got["Cyberpunk 2077"]["cache"], 0)
        self.assertEqual(got["Portal 2"]["runner"], "Native")
        self.assertTrue(got["Cyberpunk 2077"]["art"].endswith("1091500/header.jpg"))
        self.assertEqual(got["Portal 2"]["art"], "")
        self.assertEqual(got["Retro"]["runner"], "Wine")
        self.assertFalse(got["Retro"]["exists"])

    # ---- search
    def test_search_matches_all_words_and_skips_hidden(self):
        write(self.home / "Videos/Clips/clip boss fight.mp4")
        write(self.home / "Videos/clip other.mp4")
        write(self.home / ".cache/clip boss.tmp")
        hits, done = core.search(self.home, "boss CLIP")
        self.assertTrue(done)
        self.assertEqual([h["name"] for h in hits], ["clip boss fight.mp4"])

    # ---- actions
    def test_names(self):
        self.assertTrue(core.check_name("a/b"))
        self.assertTrue(core.check_name("  "))
        self.assertEqual(core.check_name("ok.txt"), "")
        write(self.home / "notes.md")
        write(self.home / "backup.tar.zst")
        write(self.home / "notes (2).md")
        self.assertEqual(core.unique_name(self.home, "notes.md"), "notes (3).md")
        self.assertEqual(core.unique_name(self.home, "backup.tar.zst"), "backup (2).tar.zst")
        self.assertEqual(core.unique_name(self.home, "fresh.md"), "fresh.md")

    def test_new_folder_and_rename(self):
        a = core.new_folder(self.home)
        b = core.new_folder(self.home)
        self.assertEqual([Path(a).name, Path(b).name], ["New folder", "New folder (2)"])
        c = core.rename(b, "Mods")
        self.assertTrue(Path(c).is_dir())
        with self.assertRaises(ValueError):
            core.rename(c, "New folder")
        self.assertTrue(Path(core.rename(c, "mods")).is_dir())   # only the case changes

    def test_copy_and_move(self):
        src = self.home / "src"
        write(src / "a.txt", "hello")
        write(src / "deep/b.bin", "x" * 10_000_000)
        dest = self.home / "dest"
        dest.mkdir()
        total, files, err = core.plan([str(src)], str(dest))
        self.assertEqual((total, files, err), (10_000_005, 2, ""))
        seen = []
        done, errors = core.transfer([str(src)], str(dest), progress=seen.append)
        self.assertEqual(errors, [])
        self.assertEqual(sum(seen), 10_000_005)
        self.assertEqual((dest / "src/a.txt").read_text(), "hello")
        done, errors = core.transfer([str(src)], str(dest))           # again: renamed
        self.assertEqual(Path(done[0]).name, "src (2)")
        done, errors = core.transfer([str(src / "a.txt")], str(dest), move=True)
        self.assertFalse((src / "a.txt").exists())
        self.assertTrue((dest / "a.txt").exists())

    def test_cannot_copy_into_itself(self):
        (self.home / "a/b").mkdir(parents=True)
        self.assertTrue(core.plan([str(self.home / "a")], str(self.home / "a/b"))[2])
        done, errors = core.transfer([str(self.home / "a")], str(self.home / "a/b"))
        self.assertEqual(done, [])
        self.assertIn("inside itself", errors[0])

    def test_cancel_removes_half_copied_file(self):
        write(self.home / "big.bin", "x" * (core.CHUNK * 3))
        (self.home / "dest").mkdir()
        calls = []
        done, errors = core.transfer([str(self.home / "big.bin")], str(self.home / "dest"),
                                     progress=calls.append, cancel=lambda: len(calls) >= 1)
        self.assertEqual(errors, ["Stopped."])
        self.assertFalse((self.home / "dest/big.bin").exists())

    def test_trash_restore_and_empty(self):
        f = write(self.home / "Documents/old.txt", "bye")
        g = write(self.home / "old.txt", "bye too")
        self.assertEqual(core.trash([str(f), str(g)], self.home), [])
        self.assertFalse(f.exists())
        items = core.trashed(self.home)
        self.assertEqual(sorted(i["name"] for i in items), ["old (2).txt", "old.txt"])
        origins = {i["name"]: i["origin"] for i in items}
        self.assertEqual(origins["old.txt"], str(f))
        back = core.restore(next(i["path"] for i in items if i["name"] == "old.txt"), self.home)
        self.assertEqual(back, str(f))
        self.assertEqual(f.read_text(), "bye")
        self.assertEqual(core.empty_trash(self.home), [])
        self.assertEqual(core.trashed(self.home), [])


if __name__ == "__main__":
    unittest.main()
