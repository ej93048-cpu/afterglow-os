"""Tests for afterglow-first-login's clean-up of old widget copies in the home folder.

    python3 -m unittest tests/test_first_login.py
"""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "system_files/usr/libexec/afterglow-first-login"


class StaleWidgetTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.config = root / "config"
        self.data = root / "data"
        self.system = root / "system-plasmoids"
        self.config.mkdir()
        (self.config / "afterglow-first-login-done").touch()   # skip the theme step
        for widget in ("org.afterglow.launcher", "org.afterglow.welcome"):
            (self.system / widget).mkdir(parents=True)

    def tearDown(self):
        self.tmp.cleanup()

    def local(self, widget):
        path = self.data / "plasma/plasmoids" / widget / "contents/ui"
        path.mkdir(parents=True)
        (path / "main.qml").write_text("// old copy\n")
        return path.parent.parent

    def run_script(self):
        env = dict(os.environ, HOME=self.tmp.name, XDG_CONFIG_HOME=str(self.config),
                   XDG_DATA_HOME=str(self.data), AFTERGLOW_SYSTEM_PLASMOIDS=str(self.system),
                   PATH="/usr/bin:/bin")
        subprocess.run(["bash", str(SCRIPT)], env=env, check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def test_moves_an_old_copy_of_an_afterglow_widget_aside(self):
        old = self.local("org.afterglow.launcher")
        self.run_script()
        self.assertFalse(old.exists())
        moved = list((self.data / "afterglow/old-widgets").iterdir())
        self.assertEqual(len(moved), 1)
        self.assertTrue(moved[0].name.startswith("org.afterglow.launcher."))
        self.assertTrue((moved[0] / "contents/ui/main.qml").exists())

    def test_leaves_other_widgets_alone(self):
        theirs = self.local("com.example.weather")
        self.run_script()
        self.assertTrue(theirs.exists())
        self.assertFalse((self.data / "afterglow/old-widgets").exists())

    def test_leaves_an_afterglow_widget_the_os_does_not_ship(self):
        dev = self.local("org.afterglow.experimental")
        self.run_script()
        self.assertTrue(dev.exists())

    def test_nothing_to_do(self):
        self.run_script()
        self.assertFalse((self.data / "afterglow/old-widgets").exists())


if __name__ == "__main__":
    unittest.main()
