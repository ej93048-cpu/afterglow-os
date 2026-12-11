"""Tests for afterglow-gamemode-power (Performance profile while a game runs), with a fake
busctl standing in for the power-profiles service.

    python3 -m unittest tests/test_gamemode_power.py
"""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "system_files/usr/libexec/afterglow-gamemode-power"

# Keeps the active profile in a file; "refuse" makes setting it fail (no Performance).
FAKE_BUSCTL = r'''#!/usr/bin/bash
state="$FAKE_DIR/profile"
case " $* " in
    *" get-property "*) [ -f "$state" ] || exit 1; printf 's "%s"\n' "$(cat "$state")" ;;
    *" set-property "*) [ -f "$FAKE_DIR/refuse" ] && exit 1; echo "${@: -1}" > "$state" ;;
esac
'''


class GameModePowerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        (self.dir / "bin").mkdir()
        (self.dir / "run").mkdir()
        busctl = self.dir / "bin/busctl"
        busctl.write_text(FAKE_BUSCTL)
        busctl.chmod(0o755)

    def tearDown(self):
        self.tmp.cleanup()

    def set_profile(self, name):
        (self.dir / "profile").write_text(name + "\n")

    def profile(self):
        return (self.dir / "profile").read_text().strip()

    def run_hook(self, arg):
        env = dict(os.environ, PATH=f"{self.dir / 'bin'}:/usr/bin:/bin",
                   FAKE_DIR=str(self.dir), XDG_RUNTIME_DIR=str(self.dir / "run"))
        r = subprocess.run([str(SCRIPT), arg], env=env, capture_output=True, text=True, timeout=10)
        return r.returncode

    def test_performance_while_playing_then_back(self):
        self.set_profile("balanced")
        self.assertEqual(self.run_hook("start"), 0)
        self.assertEqual(self.profile(), "performance")
        self.assertEqual(self.run_hook("end"), 0)
        self.assertEqual(self.profile(), "balanced")

    def test_power_saver_comes_back(self):
        self.set_profile("power-saver")
        self.run_hook("start")
        self.run_hook("end")
        self.assertEqual(self.profile(), "power-saver")

    def test_already_performance_stays(self):
        self.set_profile("performance")
        self.run_hook("start")
        self.run_hook("end")
        self.assertEqual(self.profile(), "performance")

    def test_own_change_during_game_is_kept(self):
        self.set_profile("balanced")
        self.run_hook("start")
        self.set_profile("power-saver")       # changed in Quick Settings mid-game
        self.run_hook("end")
        self.assertEqual(self.profile(), "power-saver")

    def test_no_performance_profile_leaves_things_alone(self):
        self.set_profile("balanced")
        (self.dir / "refuse").touch()
        self.assertEqual(self.run_hook("start"), 0)
        (self.dir / "refuse").unlink()
        self.run_hook("end")
        self.assertEqual(self.profile(), "balanced")
        self.assertFalse((self.dir / "run/afterglow-gamemode-profile").exists())

    def test_no_power_profiles_service(self):
        self.assertEqual(self.run_hook("start"), 0)
        self.assertEqual(self.run_hook("end"), 0)

    def test_end_without_start_does_nothing(self):
        self.set_profile("performance")
        self.run_hook("end")
        self.assertEqual(self.profile(), "performance")

    def test_usage(self):
        self.assertEqual(self.run_hook("bogus"), 2)


if __name__ == "__main__":
    unittest.main()
