"""Tests for afterglow-recent-games' art lookup for Start's wide "Jump back in" cards.

    python3 -m unittest tests/test_recent_games.py
"""
import importlib.machinery
import importlib.util
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


recent = load("afterglow_recent_games_art", REPO / "system_files/usr/libexec/afterglow-recent-games")


class WideArt(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.cache = self.root / "appcache/librarycache"

    def tearDown(self):
        self.tmp.cleanup()

    def touch(self, rel):
        p = self.cache / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"")
        return str(p)

    def test_prefers_library_hero(self):
        self.touch("1091500/header.jpg")
        hero = self.touch("1091500/library_hero.jpg")
        self.assertEqual(recent.steam_wide_art(self.root, "1091500"), hero)

    def test_new_steam_layout_with_hash_folder(self):
        hero = self.touch("1145360/3f2a/library_hero.jpg")
        self.assertEqual(recent.steam_wide_art(self.root, "1145360"), hero)

    def test_falls_back_to_header(self):
        header = self.touch("570_header.jpg")
        self.assertEqual(recent.steam_wide_art(self.root, "570"), header)

    def test_never_returns_portrait_cover(self):
        self.touch("620/library_600x900.jpg")
        self.assertEqual(recent.steam_wide_art(self.root, "620"), "")


if __name__ == "__main__":
    unittest.main()
