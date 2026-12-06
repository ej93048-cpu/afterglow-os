"""Tests for the PC side of the Afterglow Update Server
(system_files/usr/lib/afterglow-updates/updateserver.py).

    python3 -m unittest discover -s tests -v

The live test at the bottom talks to a running server; it's skipped unless
AUS_TEST_SERVER (e.g. "localhost") and AUS_TEST_KEY are set.
"""
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "system_files/usr/lib/afterglow-updates"))
import updateserver as us  # noqa: E402

GH = "ghcr.io/example/afterglow-nvidia:latest"
SRV = "updates.lan:5000/afterglow-nvidia:stable"
NOW = 1_800_000_000.0
INFO = {"server": "afterglow-update-server", "registry_port": 5000,
        "images": {"afterglow-nvidia": {"digest": "sha256:" + "a" * 64, "version": "26.12.1",
                                        "created": "2026-12-05T14:58:00.123456789Z"},
                   "afterglow": None}}
CONF = {"SERVER": "updates.lan", "KEY": "k" * 20, "FALLBACK_AFTER_HOURS": "24"}


def decide(current, conf=CONF, info=INFO, state=None, now=NOW, booted="", github=GH):
    state = {} if state is None else state
    return us.decide(current, github, conf, info, state, now, booted)


class ParseTests(unittest.TestCase):
    def test_server_addresses(self):
        self.assertEqual(us.parse_server("updates.lan"), ("updates.lan", 8443))
        self.assertEqual(us.parse_server("updates.lan:9443"), ("updates.lan", 9443))
        self.assertEqual(us.parse_server("192.0.2.10"), ("192.0.2.10", 8443))
        self.assertEqual(us.parse_server("[fd00::5]:8443"), ("[fd00::5]", 8443))
        for bad in ("", "http://x", "a b", "x:99999", "-x", "x/y", "x;rm -rf"):
            with self.assertRaises(ValueError, msg=bad):
                us.parse_server(bad)

    def test_refs(self):
        self.assertEqual(us.image_name(GH), "afterglow-nvidia")
        self.assertEqual(us.image_name("ghcr.io/x/afterglow@sha256:abc"), "afterglow")
        self.assertEqual(us.server_ref("updates.lan:9443", INFO, "afterglow"), "updates.lan:5000/afterglow:stable")

    def test_parse_time(self):
        self.assertEqual(us.parse_time("2026-12-05T14:58:00.123456789Z"), us.parse_time("2026-12-05T14:58:00Z"))
        self.assertEqual(us.parse_time("2026-12-05T15:58:00+01:00"), us.parse_time("2026-12-05T14:58:00Z"))
        self.assertEqual(us.parse_time(""), 0)
        self.assertEqual(us.parse_time("garbage"), 0)

    def test_conf_roundtrip(self):
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "update-server.conf"
            self.assertEqual(us.read_conf(p)["SERVER"], "")          # missing file: defaults
            us.write_conf({"SERVER": "updates.lan", "KEY": "abc12345", "FALLBACK_AFTER_HOURS": "6"}, p)
            c = us.read_conf(p)
            self.assertEqual((c["SERVER"], c["KEY"], c["FALLBACK_AFTER_HOURS"]), ("updates.lan", "abc12345", "6"))
            self.assertEqual(oct(p.stat().st_mode & 0o777), "0o644")


class DecideTests(unittest.TestCase):
    def test_no_server_uses_github(self):
        self.assertEqual(decide(GH, conf={"SERVER": ""}), (GH, "github"))
        # Fresh install from a locally built ISO.
        self.assertEqual(decide("localhost/afterglow-nvidia:latest", conf={"SERVER": ""}), (GH, "github"))
        self.assertEqual(decide("", conf={"SERVER": ""}), (GH, "github"))

    def test_server_removed_goes_back_to_github(self):
        self.assertEqual(decide(SRV, conf={"SERVER": ""}, state={"server_ref": SRV}), (GH, "github"))

    def test_custom_image_left_alone(self):
        mine = "quay.io/someone/experiment:latest"
        self.assertEqual(decide(mine), (mine, "custom"))
        self.assertEqual(decide(mine, conf={"SERVER": ""}), (mine, "custom"))

    def test_reachable_server_is_used(self):
        state = {}
        self.assertEqual(decide(GH, state=state), (SRV, "server"))
        self.assertEqual(state, {"server_ref": SRV, "last_ok": NOW})
        self.assertEqual(decide(SRV, state=state), (SRV, "server"))

    def test_server_without_approved_version_uses_github(self):
        info = dict(INFO, images={"afterglow-nvidia": None})
        self.assertEqual(decide(SRV, info=info, state={"server_ref": SRV, "last_ok": NOW}), (GH, "server-empty"))

    def test_unreachable_waits_then_falls_back(self):
        state = {"server_ref": SRV, "last_ok": NOW - 3600}
        self.assertEqual(decide(SRV, info=None, state=state), (SRV, "server-unreachable"))
        state = {"server_ref": SRV, "last_ok": NOW - 25 * 3600}
        self.assertEqual(decide(SRV, info=None, state=state), (GH, "fallback"))

    def test_fallback_immediately_when_configured(self):
        conf = dict(CONF, FALLBACK_AFTER_HOURS="0")
        state = {"server_ref": SRV, "last_ok": NOW - 1}
        self.assertEqual(decide(SRV, conf=conf, info=None, state=state), (GH, "fallback"))

    def test_never_reached_uses_github(self):
        self.assertEqual(decide(GH, info=None), (GH, "fallback"))
        self.assertEqual(decide("localhost/afterglow-nvidia:latest", info=None), (GH, "fallback"))

    def test_bad_fallback_setting_uses_default(self):
        conf = dict(CONF, FALLBACK_AFTER_HOURS="soon")
        state = {"server_ref": SRV, "last_ok": NOW - 3600}
        self.assertEqual(decide(SRV, conf=conf, info=None, state=state), (SRV, "server-unreachable"))

    def test_back_from_fallback_never_downgrades(self):
        state = {"server_ref": SRV, "last_ok": NOW - 30 * 86400}
        # While on GitHub this PC installed a build newer than the approved one.
        self.assertEqual(decide(GH, state=state, booted="2026-12-12T10:00:00Z"), (GH, "server-older"))
        # Same build (or older) running: go back to the server.
        self.assertEqual(decide(GH, state=state, booted="2026-12-05T14:58:00Z"), (SRV, "server"))
        self.assertEqual(decide(GH, state=state, booted="2026-12-01T00:00:00Z"), (SRV, "server"))

    def test_rollback_on_server_is_followed(self):
        # Already on the server: an older stable (a rollback by the admin) is still used.
        state = {"server_ref": SRV, "last_ok": NOW}
        self.assertEqual(decide(SRV, state=state, booted="2026-12-12T10:00:00Z"), (SRV, "server"))

    def test_server_moved(self):
        old = "old-box:5000/afterglow-nvidia:stable"
        state = {"server_ref": old, "last_ok": NOW}
        self.assertEqual(decide(old, state=state), (SRV, "server"))
        self.assertEqual(state["server_ref"], SRV)


class CheckinTests(unittest.TestCase):
    DEPS = [
        {"booted": True, "container-image-reference": "ostree-unverified-registry:" + SRV,
         "container-image-reference-digest": "sha256:" + "b" * 64, "version": "26.12"},
        {"staged": True, "container-image-reference": "ostree-unverified-registry:" + SRV,
         "container-image-reference-digest": "sha256:" + "a" * 64, "version": "26.12.1"},
    ]

    def test_payload(self):
        p = us.checkin_payload(self.DEPS, CONF, GH, {"time": NOW, "error": ""})
        self.assertEqual(p["source"], "server")
        self.assertEqual(p["edition"], "afterglow-nvidia")
        self.assertEqual(p["booted_version"], "26.12")
        self.assertEqual(p["staged_digest"], "sha256:" + "a" * 64)
        self.assertEqual(p["tracking"], SRV)
        self.assertRegex(p["id"], r"^[0-9a-f]{32}$")

    def test_payload_source_github(self):
        deps = [dict(self.DEPS[0], **{"container-image-reference": "ostree-unverified-registry:" + GH})]
        self.assertEqual(us.checkin_payload(deps, CONF, GH)["source"], "github")

    def test_checkin_without_server_is_a_noop(self):
        err, reply = us.checkin(conf={"SERVER": "", "KEY": ""})
        self.assertTrue(err)
        self.assertIsNone(reply)

    def test_checkin_unreachable_never_raises(self):
        with mock.patch.object(us, "deployments", return_value=self.DEPS), mock.patch.object(us, "TIMEOUT", 2):
            err, reply = us.checkin(conf={"SERVER": "127.0.0.1:1", "KEY": "x" * 20})
        self.assertTrue(err)
        self.assertIsNone(reply)


class EnsureSourceTests(unittest.TestCase):
    """ensure_source() end to end with bootc/rpm-ostree faked and files in a temp dir."""

    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        d = Path(self.td.name)
        (d / "image-info.json").write_text(json.dumps({"image-ref": GH}))
        self.patches = [mock.patch.object(us, n, d / f) for n, f in (
            ("CONF", "update-server.conf"), ("STATE", "state.json"), ("CA", "ca.crt"),
            ("IMAGE_INFO", "image-info.json"), ("CERTS_D", "certs.d"))]
        for p in self.patches:
            p.start()
        self.tracked = "localhost/afterglow-nvidia:latest"
        self.calls = []

        def fake_run(cmd, timeout=120):
            self.calls.append(cmd)
            if cmd[:2] == ["bootc", "status"]:
                return 0, json.dumps({"spec": {"image": {"image": self.tracked}},
                                      "status": {"booted": {"image": {"timestamp": "2026-12-05T10:00:00Z"}}}}), ""
            if cmd[0] == "unshare":
                self.tracked = cmd[-1]
                return 0, "", ""
            return 0, "", ""
        self.patches.append(mock.patch.object(us, "run", fake_run))
        self.patches[-1].start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.td.cleanup()

    def test_first_boot_without_server(self):
        self.assertEqual(us.ensure_source(), (GH, "github"))
        self.assertEqual(self.tracked, GH)
        self.assertEqual(us.ensure_source(), (GH, "github"))
        self.assertEqual(sum(c[0] == "unshare" for c in self.calls), 1)   # no second switch

    def test_server_then_outage_then_back(self):
        us.write_conf({"SERVER": "updates.lan", "KEY": "k" * 20, "FALLBACK_AFTER_HOURS": "0"})
        with mock.patch.object(us, "fetch_info", return_value=(INFO, "")):
            self.assertEqual(us.ensure_source(), (SRV, "server"))
        self.assertEqual(self.tracked, SRV)
        with mock.patch.object(us, "fetch_info", return_value=(None, "timed out")):
            self.assertEqual(us.ensure_source(), (GH, "fallback"))
        self.assertEqual(self.tracked, GH)
        self.assertEqual(us.read_state()["error"], "timed out")
        with mock.patch.object(us, "fetch_info", return_value=(INFO, "")):
            self.assertEqual(us.ensure_source(), (SRV, "server"))
        self.assertEqual(us.status()["reason"], "server")

    def test_failed_switch_is_reported(self):
        def failing(cmd, timeout=120):
            if cmd[0] == "unshare":
                return 1, "", "boom"
            return 0, json.dumps({"spec": {"image": {"image": GH}}}), ""
        with mock.patch.object(us, "run", failing), \
                mock.patch.object(us, "fetch_info", return_value=(INFO, "")):
            us.write_conf({"SERVER": "updates.lan", "KEY": "k" * 20})
            ref, _ = us.ensure_source()
        self.assertEqual(ref, GH)
        self.assertIn("boom", us.read_state()["error"])


@unittest.skipUnless(os.environ.get("AUS_TEST_SERVER") and os.environ.get("AUS_TEST_KEY"),
                     "set AUS_TEST_SERVER and AUS_TEST_KEY to test against a running server")
class LiveServerTests(EnsureSourceTests):
    """Trust-on-first-use, check-in and source choice against a real server."""

    def test_set_checkin_clear(self):
        server, key = os.environ["AUS_TEST_SERVER"], os.environ["AUS_TEST_KEY"]
        image = os.environ.get("AUS_TEST_IMAGE", "afterglow")
        gh = f"ghcr.io/example/{image}:latest"
        Path(us.IMAGE_INFO).write_text(json.dumps({"image-ref": gh}))
        self.tracked = gh
        deps = [{"booted": True, "container-image-reference": "ostree-unverified-registry:" + gh,
                 "container-image-reference-digest": os.environ.get("AUS_TEST_DIGEST", ""), "version": "26.12"}]
        with mock.patch.object(us, "deployments", return_value=deps):
            r = us.set_server(server, key)
            self.assertRegex(r["fingerprint"], r"^([0-9A-F]{2}:){31}[0-9A-F]{2}$")
            self.assertEqual(r["checkin_error"], "")
            self.assertTrue((Path(us.CERTS_D) / r["registry"] / "ca.crt").exists())
            self.assertEqual(r["tracking"], f"{r['registry']}/{image}:stable")
            self.assertTrue(r["registry"].startswith(us.parse_server(server)[0] + ":"))
            err, reply = us.checkin()
            self.assertEqual(err, "")
            print("\ncheck-in reply:", reply)
            bad = dict(us.read_conf(), KEY="wrong-key-123")
            self.assertIn("key", us.checkin(conf=bad)[0])
        r = us.clear_server()
        self.assertEqual(r["tracking"], gh)
        self.assertFalse(Path(us.CA).exists())


if __name__ == "__main__":
    unittest.main()
