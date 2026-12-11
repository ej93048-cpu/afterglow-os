"""Tests for afterglow-protondb (ProtonDB ratings) and the ratings on the Start menu's
"Jump back in" games, without the network.

    python3 -m unittest tests/test_protondb.py
"""
import importlib.machinery
import importlib.util
import io
import json
import tempfile
import time
import unittest
import urllib.error
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parent.parent
LIBEXEC = REPO / "system_files/usr/libexec"


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


pdb = load("afterglow_protondb", LIBEXEC / "afterglow-protondb")
recent = load("afterglow_recent_games", LIBEXEC / "afterglow-recent-games")

SUMMARY = {"bestReportedTier": "platinum", "confidence": "strong", "score": 0.79,
           "tier": "gold", "total": 2115, "trendingTier": "platinum"}


class Response(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): self.close()


class ProtonDBTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.cache = Path(self.tmp.name) / "afterglow/protondb.json"
        p = mock.patch.object(pdb, "CACHE", self.cache)
        p.start()
        self.addCleanup(p.stop)
        self.addCleanup(self.tmp.cleanup)

    def test_parse_summary(self):
        r = pdb.parse_summary(SUMMARY, now=100)
        self.assertEqual(r, {"tier": "gold", "trending": "platinum", "best": "platinum",
                             "confidence": "strong", "reports": 2115, "checked": 100})

    def test_parse_unknown_tier_is_pending(self):
        self.assertEqual(pdb.parse_summary({"tier": "weird"})["tier"], "pending")

    def test_fetch_ok(self):
        opener = lambda req, timeout: Response(json.dumps(SUMMARY).encode())
        self.assertEqual(pdb.fetch("1245620", opener)["tier"], "gold")

    def test_fetch_404_is_pending(self):
        def opener(req, timeout):
            raise urllib.error.HTTPError(req.full_url, 404, "nf", {}, None)
        r = pdb.fetch("1", opener)
        self.assertEqual(r["tier"], "pending")
        self.assertNotIn("error", r)

    def test_fetch_offline(self):
        def opener(req, timeout):
            raise urllib.error.URLError("no network")
        self.assertIn("error", pdb.fetch("1", opener))

    def test_lookup_fetches_once_then_uses_cache(self):
        calls = []

        def fetcher(a):
            calls.append(a)
            return pdb.parse_summary(SUMMARY)
        self.assertEqual(pdb.lookup(["10", "10", "abc"], fetcher=fetcher)["10"]["tier"], "gold")
        self.assertEqual(calls, ["10"])           # duplicates and bad ids dropped
        pdb.lookup(["10"], fetcher=fetcher)
        self.assertEqual(calls, ["10"])           # fresh in cache: no second fetch

    def test_stale_entry_refetched(self):
        self.cache.parent.mkdir(parents=True)
        old = dict(pdb.parse_summary(SUMMARY), checked=int(time.time()) - pdb.MAX_AGE - 1)
        self.cache.write_text(json.dumps({"10": old}))
        self.assertEqual(pdb.stale_ids(["10"], pdb.load_cache()), ["10"])
        r = pdb.lookup(["10"], fetcher=lambda a: dict(pdb.parse_summary(SUMMARY), tier="silver"))
        self.assertEqual(r["10"]["tier"], "silver")

    def test_offline_keeps_last_rating(self):
        self.cache.parent.mkdir(parents=True)
        old = dict(pdb.parse_summary(SUMMARY), checked=0)
        self.cache.write_text(json.dumps({"10": old}))
        r = pdb.lookup(["10"], fetcher=lambda a: {"error": "URLError", "checked": int(time.time())})
        self.assertEqual(r["10"]["tier"], "gold")
        self.assertNotIn("error", r["10"])
        # ...and the failure is retried after RETRY_AGE, not straight away
        self.assertEqual(pdb.stale_ids(["10"], pdb.load_cache()), [])

    def test_offline_mode_never_fetches(self):
        def fetcher(a):
            raise AssertionError("fetched")
        self.assertEqual(pdb.lookup(["10"], network=False, fetcher=fetcher), {})

    def test_installed_steam_games(self):
        root = Path(self.tmp.name) / "Steam"
        (root / "steamapps").mkdir(parents=True)
        for appid, name in (("1245620", "ELDEN RING"), ("1493710", "Proton Experimental"), ("70", "Half-Life")):
            (root / f"steamapps/appmanifest_{appid}.acf").write_text(
                f'"AppState"\n{{\n\t"appid"\t\t"{appid}"\n\t"name"\t\t"{name}"\n}}\n')
        games = pdb.installed_steam_games([root])
        self.assertEqual(games, [{"id": "1245620", "title": "ELDEN RING"}, {"id": "70", "title": "Half-Life"}])


class RecentGamesTests(unittest.TestCase):
    def test_ratings_added_to_steam_games_only(self):
        fake = mock.Mock()
        fake.lookup.return_value = {"10": {"tier": "gold"}}
        games = [{"source": "steam", "id": "10"}, {"source": "steam", "id": "20"},
                 {"source": "heroic", "id": "10"}]
        recent.add_protondb(games, fake)
        fake.lookup.assert_called_once_with(["10", "20"], network=False)
        fake.refresh_in_background.assert_called_once_with(["10", "20"])
        self.assertEqual(games[0]["protondb"], {"tier": "gold"})
        self.assertNotIn("protondb", games[1])
        self.assertNotIn("protondb", games[2])


if __name__ == "__main__":
    unittest.main()
