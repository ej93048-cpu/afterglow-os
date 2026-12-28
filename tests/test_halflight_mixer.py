"""Safety checks for Halflight's per-application mixer (no real audio changes)."""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
from pathlib import Path
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader(
    "halflight_mixer", str(ROOT / "cachyos/overlay/usr/libexec/halflight-mixer"))
mixer = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(mixer)

LIST = ["--format=json", "list", "sink-inputs"]
STREAMS = json.dumps([
    {"index": 41, "properties": {"application.name": "First player"},
     "volume": {"front-left": {"value": 32768}, "front-right": {"value": 65536}}, "mute": False},
    {"index": 42, "properties": {"media.name": "Second player"},
     "volume": {"mono": {"value": 16384}}, "mute": True},
])


class MixerTests(unittest.TestCase):
    def test_list_only_reads_playback_streams(self):
        out = io.StringIO()
        with patch.object(mixer, "run", return_value=STREAMS) as run, contextlib.redirect_stdout(out):
            mixer.main(["list"])
        self.assertEqual(json.loads(out.getvalue()), {"available": True, "streams": [
            {"id": 41, "name": "First player", "level": 100, "muted": False},
            {"id": 42, "name": "Second player", "level": 25, "muted": True},
        ]})
        run.assert_called_once_with(LIST)

    def test_volume_and_mute_only_target_selected_stream(self):
        for args, command in [
            (["volume", "41", "35"], ["set-sink-input-volume", "41", "35%"]),
            (["mute", "42"], ["set-sink-input-mute", "42", "toggle"]),
            (["volume", "41", "170"], ["set-sink-input-volume", "41", "100%"]),
        ]:
            with self.subTest(args=args), patch.object(mixer, "run", side_effect=[STREAMS, ""]) as run:
                mixer.main(args)
                self.assertEqual([call.args[0] for call in run.call_args_list], [LIST, command])

    def test_missing_stream_does_not_change_anything(self):
        with patch.object(mixer, "run", return_value=STREAMS) as run:
            with self.assertRaises(SystemExit):
                mixer.main(["mute", "999"])
            run.assert_called_once_with(LIST)

    def test_unavailable_audio_reports_unavailable_without_writes(self):
        out = io.StringIO()
        with patch.object(mixer, "run", return_value=None) as run, contextlib.redirect_stdout(out):
            mixer.main(["list"])
            run.assert_called_once_with(LIST)
        self.assertEqual(json.loads(out.getvalue()), {"available": False, "streams": []})


if __name__ == "__main__":
    unittest.main()
