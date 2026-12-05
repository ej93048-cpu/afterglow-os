"""Unit tests for server helpers that don't need the registry or skopeo.

    python3 -m unittest discover -s server/tests -v
"""
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "app"))
import server as s  # noqa: E402

A, B = "sha256:" + "a" * 64, "sha256:" + "b" * 64


class Base(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        d = Path(self.td.name)
        self.p = [mock.patch.object(s, n, d / f) for n, f in
                  (("SETTINGS_FILE", "settings.json"), ("PCS_FILE", "pcs.json"), ("STATE_FILE", "state.json"))]
        for p in self.p:
            p.start()
        s.SEC = {"session_key": "x" * 64}
        s.STATE = s.load_state()
        s.STATE["images"]["afterglow"].update(
            stable=A, approved=[{"digest": A, "version": "26.12.1", "created": "", "approved_at": 0}])

    def tearDown(self):
        for p in self.p:
            p.stop()
        self.td.cleanup()


class AuthTests(Base):
    def test_password(self):
        h = s.hash_password("correct horse", rounds=1000)
        self.assertTrue(s.check_password("correct horse", h))
        self.assertFalse(s.check_password("wrong", h))
        self.assertFalse(s.check_password("x", "garbage"))

    def test_signing(self):
        v = s.sign("123:abc")
        self.assertEqual(s.unsign(v), "123:abc")
        self.assertIsNone(s.unsign(v[:-1] + ("0" if v[-1] != "0" else "1")))
        self.assertIsNone(s.unsign(""))


class PcTests(Base):
    def rec(self, **kw):
        r = {"edition": "afterglow", "booted_digest": B, "staged_digest": "", "source": "server",
             "last_seen": time.time()}
        r.update(kw)
        return r

    def test_status(self):
        self.assertEqual(s.pc_status(self.rec(booted_digest=A))[0], "ok")
        self.assertEqual(s.pc_status(self.rec(staged_digest=A))[0], "pending")
        kind, text = s.pc_status(self.rec())
        self.assertEqual(kind, "update")
        self.assertIn("26.12.1", text)
        self.assertEqual(s.pc_status(self.rec(source="github", booted_digest=A))[0], "warn")
        self.assertEqual(s.pc_status(self.rec(booted_digest=A, last_seen=time.time() - 10 * 86400))[0], "warn")
        self.assertEqual(s.pc_status(self.rec(edition="afterglow-nvidia"))[0], "unknown")

    def test_checkin_validates_and_trims(self):
        with self.assertRaises(ValueError):
            s.checkin({"id": "../../etc/passwd"}, "192.0.2.1")
        s.checkin({"id": "f" * 32, "hostname": "h" * 500, "edition": "afterglow", "booted_digest": A,
                   "unexpected": "ignored"}, "192.0.2.1")
        rec = s.pcs()["f" * 32]
        self.assertEqual(len(rec["hostname"]), 64)
        self.assertNotIn("unexpected", rec)

    def test_api_info_has_no_secrets(self):
        with mock.patch.object(s, "ca_fingerprint", return_value="AA"):
            info = s.api_info()
        self.assertEqual(info["images"]["afterglow"]["digest"], A)
        self.assertIsNone(info["images"]["afterglow-nvidia"])
        self.assertNotIn("x" * 10, repr(info))


class MiscTests(unittest.TestCase):
    def test_version_sort(self):
        tags = ["26.12", "26.12.1", "26.9", "27.01", "26.12.20261205"]
        self.assertEqual(sorted(tags, key=s.version_key, reverse=True)[0], "27.01")
        self.assertLess(s.version_key("26.9"), s.version_key("26.12"))

    def test_is_ip(self):
        self.assertTrue(s.is_ip("192.0.2.1"))
        self.assertTrue(s.is_ip("fd00::1"))
        self.assertFalse(s.is_ip("updates.lan"))


if __name__ == "__main__":
    unittest.main()
