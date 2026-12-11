"""Tests for afterglow-clips (one-key game clips), without a recorder or a desktop.

    python3 -m unittest tests/test_clips.py
"""
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "system_files/usr/libexec/afterglow-clips"
loader = importlib.machinery.SourceFileLoader("afterglow_clips", str(SCRIPT))
spec = importlib.util.spec_from_loader("afterglow_clips", loader)
clips = importlib.util.module_from_spec(spec)
loader.exec_module(clips)


class Done:
    def __init__(self, returncode=0, stdout=""):
        self.returncode = returncode
        self.stdout = stdout


class ClipsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        (root / "run").mkdir()
        self.env = mock.patch.dict(os.environ, {
            "XDG_CONFIG_HOME": str(root / "config"),
            "XDG_RUNTIME_DIR": str(root / "run"),
            "HOME": str(root / "home"),
        })
        self.env.start()

    def tearDown(self):
        self.env.stop()
        self.tmp.cleanup()

    def state(self):
        return json.loads(clips.state_file().read_text())

    # ---------------------------------------------------------------- settings
    def test_defaults_without_settings(self):
        conf = clips.load_config()
        self.assertEqual(conf["seconds"], 30)
        self.assertTrue(conf["enabled"])
        self.assertEqual(clips.clips_folder(conf), Path(self.tmp.name) / "home/Videos/Clips")

    def test_settings_are_clamped_and_unknown_keys_dropped(self):
        clips.save_config({"seconds": 9999, "folder": "/x", "rm": "-rf"})
        conf = clips.load_config()
        self.assertEqual(conf["seconds"], 300)
        self.assertEqual(conf["folder"], "/x")
        self.assertNotIn("rm", conf)
        clips.save_config({"seconds": "lots"})
        self.assertEqual(clips.load_config()["seconds"], 30)

    def test_broken_settings_file_falls_back(self):
        d = Path(os.environ["XDG_CONFIG_HOME"]) / "afterglow"
        d.mkdir(parents=True)
        (d / "clips.json").write_text("{nope")
        self.assertEqual(clips.load_config(), clips.DEFAULTS)

    # ---------------------------------------------------------------- recorder
    def test_recorder_command(self):
        cmd = clips.recorder_command(clips.load_config(), "DP-1")
        self.assertEqual(cmd[0], "gpu-screen-recorder")
        args = dict(zip(cmd[1::2], cmd[2::2]))
        self.assertEqual(args["-w"], "DP-1")
        self.assertEqual(args["-r"], "30")
        self.assertEqual(args["-replay-storage"], "ram")
        self.assertEqual(args["-a"], "default_output")
        self.assertEqual(args["-sc"], "/usr/libexec/afterglow-clips")

    def test_no_audio(self):
        cmd = clips.recorder_command(dict(clips.DEFAULTS, audio=False), "screen")
        self.assertNotIn("-a", cmd)

    def test_primary_screen(self):
        out = json.dumps({"outputs": [
            {"name": "HDMI-A-1", "enabled": True, "connected": True, "priority": 2},
            {"name": "DP-2", "enabled": False, "connected": True, "priority": 1},
            {"name": "DP-1", "enabled": True, "connected": True, "priority": 1},
        ]})
        with mock.patch.object(clips.subprocess, "run", return_value=Done(stdout=out)):
            self.assertEqual(clips.primary_screen(), "DP-1")
        with mock.patch.object(clips.subprocess, "run", side_effect=OSError):
            self.assertEqual(clips.primary_screen(), "screen")

    def test_should_run_only_on_the_kde_desktop(self):
        with mock.patch.object(clips.shutil, "which", return_value="/usr/bin/gpu-screen-recorder"):
            self.assertTrue(clips.should_run({"XDG_CURRENT_DESKTOP": "KDE"}, clips.DEFAULTS))
            self.assertFalse(clips.should_run({"XDG_CURRENT_DESKTOP": "gamescope"}, clips.DEFAULTS))
            self.assertFalse(clips.should_run({"XDG_CURRENT_DESKTOP": "KDE"},
                                              dict(clips.DEFAULTS, enabled=False)))
        with mock.patch.object(clips.shutil, "which", return_value=None):
            self.assertFalse(clips.should_run({"XDG_CURRENT_DESKTOP": "KDE"}, clips.DEFAULTS))

    # ---------------------------------------------------------------- saving
    def test_save_signals_the_buffer(self):
        calls = []

        def systemctl(*args):
            calls.append(args)
            return Done(0)
        with mock.patch.object(clips.shutil, "which", return_value="/usr/bin/x"), \
             mock.patch.object(clips, "systemctl", side_effect=systemctl):
            self.assertEqual(clips.main(["save"]), 0)
        self.assertEqual(self.state()["state"], "saving")
        self.assertIn("--signal=10", calls[-1])            # SIGUSR1: save the buffer
        self.assertIn("--kill-whom=main", calls[-1])

    def test_save_when_off(self):
        with mock.patch.object(clips.shutil, "which", return_value="/usr/bin/x"), \
             mock.patch.object(clips, "systemctl", return_value=Done(3)):
            self.assertEqual(clips.main(["save"]), 1)
        self.assertEqual(self.state()["state"], "off")

    def test_save_without_recorder(self):
        with mock.patch.object(clips.shutil, "which", return_value=None):
            self.assertEqual(clips.main(["save"]), 1)
        self.assertEqual(self.state()["state"], "missing")

    def test_recorder_hook_marks_clip_saved(self):
        path = "/home/me/Videos/Clips/Replay_2026-12-11_17-40-12.mp4"
        with mock.patch.object(clips.shutil, "which", return_value=None):
            self.assertEqual(clips.main([path, "replay"]), 0)
        s = self.state()
        self.assertEqual((s["state"], s["path"]), ("saved", path))
        self.assertGreater(s["id"], 0)

    def test_screenshots_are_not_clips(self):
        self.assertEqual(clips.main(["/tmp/shot.png", "screenshot"]), 0)
        self.assertFalse(clips.state_file().exists())

    def test_turning_off_and_on_is_remembered(self):
        with mock.patch.object(clips, "systemctl", return_value=Done(0)) as sc:
            clips.main(["off"])
            self.assertFalse(clips.load_config()["enabled"])
            self.assertEqual(sc.call_args.args, ("stop", clips.SERVICE))
            clips.main(["on"])
            self.assertTrue(clips.load_config()["enabled"])
            self.assertEqual(sc.call_args.args, ("start", clips.SERVICE))

    def test_unknown_command(self):
        with mock.patch("sys.stderr"):
            self.assertEqual(clips.main(["dance"]), 2)


if __name__ == "__main__":
    unittest.main()
