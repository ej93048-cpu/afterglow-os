"""Tests for afterglow-power (forced shut down / restart), with fake qdbus-qt6 and systemctl.

    python3 -m unittest tests/test_power.py
"""
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "system_files/usr/libexec/afterglow-power"


class PowerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.bin = Path(self.tmp.name)
        self.log = self.bin / "calls.log"

    def tearDown(self):
        self.tmp.cleanup()

    def fake(self, name, exit_code=0):
        p = self.bin / name
        p.write_text(f'#!/usr/bin/bash\necho "{name} $*" >> "{self.log}"\nexit {exit_code}\n')
        p.chmod(0o755)

    def run_power(self, *args, grace="0"):
        env = dict(os.environ, PATH=f"{self.bin}:/usr/bin:/bin", AFTERGLOW_POWER_GRACE=grace)
        r = subprocess.run([str(SCRIPT), *args], env=env, capture_output=True, text=True, timeout=10)
        time.sleep(0.1)  # the background qdbus call
        calls = self.log.read_text().splitlines() if self.log.exists() else []
        return r.returncode, calls

    def test_shutdown_asks_plasma_then_forces(self):
        self.fake("qdbus-qt6")
        self.fake("systemctl")
        code, calls = self.run_power("shutdown")
        self.assertEqual(code, 0)
        self.assertIn("qdbus-qt6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndShutdown", calls)
        self.assertIn("systemctl poweroff --check-inhibitors=no", calls)

    def test_restart(self):
        self.fake("qdbus-qt6")
        self.fake("systemctl")
        _, calls = self.run_power("restart")
        self.assertIn("qdbus-qt6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndReboot", calls)
        self.assertIn("systemctl reboot --check-inhibitors=no", calls)

    def test_no_plasma_forces_straight_away(self):
        self.fake("qdbus-qt6", exit_code=1)
        self.fake("systemctl")
        start = time.monotonic()
        _, calls = self.run_power("shutdown", grace="5")
        self.assertLess(time.monotonic() - start, 4)
        self.assertNotIn("logoutAndShutdown", " ".join(calls))
        self.assertIn("systemctl poweroff --check-inhibitors=no", calls)

    def test_waits_for_grace_before_forcing(self):
        self.fake("qdbus-qt6")
        self.fake("systemctl")
        start = time.monotonic()
        self.run_power("shutdown", grace="1")
        self.assertGreaterEqual(time.monotonic() - start, 1)

    def test_bad_argument(self):
        self.fake("qdbus-qt6")
        self.fake("systemctl")
        code, calls = self.run_power("explode")
        self.assertEqual(code, 2)
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
