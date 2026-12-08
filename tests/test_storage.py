"""Tests for Afterglow Storage's core, against a made-up home with Steam libraries.

    python3 -m unittest tests/test_storage.py
"""
import importlib.util
import os
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("storage_core", REPO / "system_files/usr/lib/afterglow-storage/core.py")
core = importlib.util.module_from_spec(spec)
spec.loader.exec_module(core)


def write(path, text="x" * 5000):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


class StorageTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = Path(self.tmp.name) / "home"
        self.steam = self.home / ".local/share/Steam/steamapps"
        self.extra = Path(self.tmp.name) / "games/SteamLibrary/steamapps"
        self.extra.mkdir(parents=True)
        write(self.steam / "libraryfolders.vdf",
              '"libraryfolders"\n{\n "0"\n {\n  "path" "%s"\n }\n "1"\n {\n  "path" "%s"\n }\n}\n'
              % (self.home / ".local/share/Steam", self.extra.parent))
        write(self.steam / "appmanifest_620.acf", '"AppState"\n{\n "appid" "620"\n "name" "Portal 2"\n}\n')
        write(self.extra / "appmanifest_1091500.acf", '"AppState"\n{\n "name" "Cyberpunk 2077"\n}\n')
        # shader caches: installed (620, 1091500) and leftover (400)
        write(self.steam / "shadercache/620/fozpipelinesv6/cache.foz")
        write(self.extra / "shadercache/1091500/cache.foz")
        write(self.steam / "shadercache/400/cache.foz")
        # prefixes: installed game, leftover without saves, leftover with saves, a shortcut
        write(self.extra / "compatdata/1091500/pfx/system.reg")
        write(self.steam / "compatdata/300/pfx/system.reg")
        write(self.steam / "compatdata/500/pfx/drive_c/users/steamuser/AppData/Roaming/Game/save.dat")
        write(self.steam / "compatdata/3000000000/pfx/system.reg")
        write(self.home / ".cache/thumbnails/large/a.png")
        self.proc = Path(self.tmp.name) / "proc"
        (self.proc / "1").mkdir(parents=True)
        (self.proc / "1/comm").write_text("systemd\n")
        core.PROC = self.proc

    def tearDown(self):
        self.tmp.cleanup()

    def scan(self):
        return {c["key"]: c for c in core.scan(self.home, with_system=False)}

    def test_libraries(self):
        libs = [p.resolve() for p in core.steam_libraries(self.home)]
        self.assertEqual(libs, [self.steam.resolve(), self.extra.resolve()])
        self.assertEqual(core.installed_games(core.steam_libraries(self.home)),
                         {"620": "Portal 2", "1091500": "Cyberpunk 2077"})

    def test_shader_caches(self):
        items = {i["appid"]: i for i in self.scan()["shader"]["items"]}
        self.assertEqual(set(items), {"620", "1091500", "400"})
        self.assertTrue(items["400"]["selected"])
        self.assertFalse(items["620"]["selected"])
        self.assertEqual(items["620"]["name"], "Portal 2")
        self.assertGreater(items["400"]["size"], 0)

    def test_proton_leftovers(self):
        items = {i["appid"]: i for i in self.scan()["proton"]["items"]}
        # Installed game's prefix and the non-Steam shortcut's are never leftovers.
        self.assertEqual(set(items), {"300", "500"})
        self.assertFalse(items["300"]["saves"])
        self.assertTrue(items["300"]["selected"])
        self.assertTrue(items["500"]["saves"])
        self.assertFalse(items["500"]["selected"])

    def test_clean_removes_only_allowed(self):
        cats = self.scan()
        ids = [i["id"] for c in cats.values() for i in c["items"] if i["selected"]]
        ids.append(f"compatdata:{self.home}")                     # not a prefix: refused
        ids.append(f"shadercache:{self.steam / 'compatdata'}")     # not a game folder: refused
        freed, errors = core.clean(ids, self.home, admin="/bin/false")
        self.assertGreater(freed, 0)
        self.assertEqual(len(errors), 2)
        self.assertFalse((self.steam / "shadercache/400").exists())
        self.assertFalse((self.steam / "compatdata/300").exists())
        self.assertTrue((self.steam / "compatdata/500").exists())
        self.assertTrue((self.steam / "shadercache/620").exists())
        self.assertTrue((self.home / ".cache/thumbnails").is_dir())
        self.assertFalse((self.home / ".cache/thumbnails/large").exists())
        self.assertTrue(self.home.exists())

    def test_symlinked_folder_not_followed(self):
        outside = Path(self.tmp.name) / "precious"
        write(outside / "keep.txt")
        os.symlink(outside, self.steam / "shadercache/700")
        ids = [i["id"] for i in self.scan()["shader"]["items"]]
        self.assertNotIn(f"shadercache:{self.steam / 'shadercache/700'}", ids)
        _, errors = core.clean([f"shadercache:{self.steam / 'shadercache/700'}"], self.home)
        self.assertTrue(errors)
        self.assertTrue((outside / "keep.txt").exists())

    def test_steam_running_blocks_steam_items(self):
        (self.proc / "42").mkdir()
        (self.proc / "42/comm").write_text("steam\n")
        freed, errors = core.clean([f"shadercache:{self.steam / 'shadercache/400'}"], self.home)
        self.assertEqual(freed, 0)
        self.assertIn("Close Steam", errors[0])
        self.assertTrue((self.steam / "shadercache/400").exists())

    def test_parse_unused(self):
        new = ("These runtimes in installation 'system' are not used by any application and will be removed:\n\n"
               "        ID                                   Branch    Op\n"
               " 1. [-] org.freedesktop.Platform.GL.default  23.08     r\n"
               " 2.     org.kde.Platform                     x86_64    6.6\n")
        self.assertEqual(core.parse_unused(new, arch="x86_64"),
                         ["org.freedesktop.Platform.GL.default/x86_64/23.08", "org.kde.Platform/x86_64/6.6"])
        old = "        org.gnome.Platform/x86_64/45\n"
        self.assertEqual(core.parse_unused(old), ["org.gnome.Platform/x86_64/45"])
        self.assertEqual(core.parse_unused("Nothing unused to uninstall\n"), [])

    def test_old_deployments(self):
        deps = [{"booted": True, "version": "27.02.1"}, {"staged": True, "version": "27.02.2"},
                {"version": "27.02"}]
        self.assertEqual([d["version"] for d in core.old_deployments(deps)], ["27.02"])

    def test_human(self):
        self.assertEqual(core.human(999), "999 bytes")
        self.assertEqual(core.human(4_200_000_000), "4.2 GB")


if __name__ == "__main__":
    unittest.main()
