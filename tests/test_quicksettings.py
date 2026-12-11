"""Tests for the Quick Settings back end: sound outputs, the microphone, Night Light,
Do Not Disturb and the "best screen settings" offered by Afterglow Welcome.

    python3 -m unittest tests/test_quicksettings.py
"""
import datetime
import importlib.machinery
import importlib.util
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
loader = importlib.machinery.SourceFileLoader(
    "quicksettings", str(REPO / "system_files/usr/libexec/afterglow-quicksettings"))
spec = importlib.util.spec_from_loader("quicksettings", loader)
qs = importlib.util.module_from_spec(spec)
loader.exec_module(qs)


def node(nid, name, desc, cls="Audio/Sink", **extra):
    props = {"media.class": cls, "node.name": name, "node.description": desc}
    props.update(extra)
    return {"id": nid, "type": "PipeWire:Interface:Node", "info": {"props": props}}


def default_meta(name, as_string=False):
    value = '{"name":"%s"}' % name if as_string else {"name": name}
    return {"id": 30, "type": "PipeWire:Interface:Metadata", "props": {"metadata.name": "default"},
            "metadata": [{"subject": 0, "key": "default.audio.sink", "value": value}]}


DUMP = [
    node(51, "alsa_output.pci-0000_0c_00.4.analog-stereo", "Starship/Matisse HD Audio Controller Analog Stereo"),
    node(52, "alsa_output.pci-0000_03_00.1.hdmi-stereo", "Navi 31 HDMI/DP Audio Digital Stereo (HDMI)",
         **{"node.nick": "LG ULTRAGEAR"}),
    node(53, "bluez_output.AA_BB_CC_DD_EE_FF.1", "WH-1000XM5", **{"device.api": "bluez5"}),
    node(54, "alsa_output.usb-SteelSeries_Arctis_7-00.analog-stereo", "Arctis 7 Game",
         **{"device.bus": "usb"}),
    node(55, "auto_null", "Dummy Output"),
    node(60, "alsa_input.pci-0000_0c_00.4.analog-stereo", "Microphone", cls="Audio/Source"),
    default_meta("alsa_output.pci-0000_03_00.1.hdmi-stereo"),
]


class AudioOutputsTest(unittest.TestCase):
    def test_lists_outputs_only(self):
        ids = [o["id"] for o in qs.audio_outputs(DUMP)]
        self.assertEqual(sorted(ids), ["51", "52", "53", "54"])   # no dummy, no microphone

    def test_default_and_names(self):
        outs = {o["id"]: o for o in qs.audio_outputs(DUMP)}
        self.assertTrue(outs["52"]["default"])
        self.assertFalse(outs["51"]["default"])
        self.assertEqual(outs["52"]["label"], "LG ULTRAGEAR")       # named after the screen
        self.assertEqual(outs["52"]["icon"], "video-display")
        self.assertEqual(outs["53"]["icon"], "audio-headphones")
        self.assertEqual(outs["54"]["icon"], "audio-headset")
        self.assertEqual(outs["51"]["icon"], "audio-speakers")

    def test_default_given_as_json_text(self):
        dump = DUMP[:-1] + [default_meta("bluez_output.AA_BB_CC_DD_EE_FF.1", as_string=True)]
        outs = {o["id"]: o for o in qs.audio_outputs(dump)}
        self.assertTrue(outs["53"]["default"])

    def test_empty(self):
        self.assertEqual(qs.audio_outputs([]), [])


def stream(nid, app, state="running", **extra):
    n = node(nid, "stream." + app, app, cls="Stream/Input/Audio", **{"application.name": app, **extra})
    n["info"]["state"] = state
    return n


def link(src, dst):
    return {"id": 900 + dst, "type": "PipeWire:Interface:Link",
            "info": {"output-node-id": src, "input-node-id": dst, "state": "active"}}


VOL_LIVE = "Volume: 1.00\n"
VOL_MUTED = "Volume: 1.00 [MUTED]\n"


class MicTest(unittest.TestCase):
    def test_nobody_listening(self):
        self.assertEqual(qs.mic(DUMP, VOL_LIVE), {"available": True, "muted": False, "inUse": []})

    def test_discord_in_a_call(self):
        dump = DUMP + [stream(70, "Discord"), link(60, 70)]
        m = qs.mic(dump, VOL_MUTED)
        self.assertEqual(m["inUse"], ["Discord"])
        self.assertTrue(m["muted"])

    def test_paused_stream_not_counted(self):
        dump = DUMP + [stream(70, "Discord", state="idle"), link(60, 70)]
        self.assertEqual(qs.mic(dump, VOL_LIVE)["inUse"], [])

    def test_recording_desktop_sound_not_counted(self):
        # OBS capturing what you hear: linked from a sink (its monitor), not a source
        dump = DUMP + [stream(71, "OBS"), link(51, 71),
                       stream(72, "Volume meter", **{"stream.monitor": "true"}), link(60, 72)]
        self.assertEqual(qs.mic(dump, VOL_LIVE)["inUse"], [])

    def test_each_app_once(self):
        dump = DUMP + [stream(70, "Discord"), link(60, 70), stream(73, "Discord"), link(60, 73),
                       stream(74, "Firefox"), link(60, 74)]
        self.assertEqual(qs.mic(dump, VOL_LIVE)["inUse"], ["Discord", "Firefox"])

    def test_no_microphone(self):
        self.assertFalse(qs.mic([], "")["available"])


class NightLightTest(unittest.TestCase):
    def test_off(self):
        n = qs.night_light("false\n", "DarkLight\n", {"available": True, "running": False, "daylight": True})
        self.assertEqual(n, {"available": True, "on": False, "constant": False, "warm": False})

    def test_on_from_quick_settings(self):
        n = qs.night_light("true\n", "Constant\n", {"available": True, "running": True, "daylight": False})
        self.assertTrue(n["on"] and n["constant"] and n["warm"])

    def test_scheduled_daytime(self):
        n = qs.night_light("true\n", "DarkLight\n", {"available": True, "running": True, "daylight": True})
        self.assertTrue(n["on"])
        self.assertFalse(n["constant"] or n["warm"])

    def test_scheduled_night(self):
        n = qs.night_light("true\n", "DarkLight\n", {"available": True, "running": True, "daylight": False})
        self.assertTrue(n["warm"])

    def test_paused(self):
        n = qs.night_light("true\n", "Constant\n", {"running": False})
        self.assertFalse(n["warm"])

    def test_kwin_not_answering(self):
        n = qs.night_light("true\n", "Constant\n", {})
        self.assertEqual(n, {"available": True, "on": True, "constant": True, "warm": True})


class DoNotDisturbTest(unittest.TestCase):
    NOW = datetime.datetime(2026, 12, 8, 15, 0, 0)

    def test_off_by_default_with_fullscreen_auto(self):
        self.assertEqual(qs.dnd("", now=self.NOW), {"on": False, "whenFullscreen": True})

    def test_on_until_later(self):
        text = "[DoNotDisturb]\nUntil=2027,12,8,15,0,0\n"
        self.assertTrue(qs.dnd(text, now=self.NOW)["on"])

    def test_expired(self):
        text = "[DoNotDisturb]\nUntil=2026,12,8,14,0,0\n"
        self.assertFalse(qs.dnd(text, now=self.NOW)["on"])

    def test_fractional_seconds_and_time_zone(self):
        text = "[DoNotDisturb]\nUntil=2026,12,8,16,30,12.5,Europe/London\n"
        self.assertTrue(qs.dnd(text, now=self.NOW)["on"])

    def test_fullscreen_switched_off(self):
        text = "[DoNotDisturb]\nWhenFullscreen=false\n"
        self.assertFalse(qs.dnd(text, now=self.NOW)["whenFullscreen"])

    def test_until_written_a_year_ahead(self):
        self.assertEqual(qs.dnd_until(self.NOW), "2027,12,8,15,0,0")
        self.assertEqual(qs.dnd_until(datetime.datetime(2028, 2, 29, 9, 5, 7)), "2029,2,28,9,5,7")
        text = "[DoNotDisturb]\nUntil=%s\n" % qs.dnd_until(self.NOW)
        self.assertTrue(qs.dnd(text, now=self.NOW)["on"])


def screen(name, hz, mode_id, rates, vrr="never", vrr_capable=True, enabled=True):
    return {"name": name, "label": name, "enabled": enabled, "modeId": mode_id,
            "width": 2560, "height": 1440, "hz": hz, "vrrCapable": vrr_capable, "vrr": vrr,
            "resolutions": [{"width": 3840, "height": 2160, "rates": [{"hz": 60, "id": "99"}]},
                            {"width": 2560, "height": 1440, "rates": rates}]}


class BestScreensTest(unittest.TestCase):
    RATES = [{"hz": 165, "id": "3"}, {"hz": 144, "id": "4"}, {"hz": 60, "id": "7"}]

    def test_slow_screen_without_vrr(self):
        [s] = qs.best_screens({"screens": [screen("DP-1", 60, "7", self.RATES)]})
        self.assertEqual(s["bestHz"], 165)
        self.assertTrue(s["turnOnVrr"])
        self.assertEqual(s["apply"], ["output.DP-1.mode.3", "output.DP-1.vrrpolicy.automatic"])
        self.assertEqual(s["revert"], ["output.DP-1.mode.7", "output.DP-1.vrrpolicy.never"])
        # every setting it would pass on is one screen-set allows
        for setting in s["apply"] + s["revert"]:
            self.assertTrue(any(r.match(setting) for r in qs.SETTING_RES), setting)

    def test_already_best(self):
        [s] = qs.best_screens({"screens": [screen("DP-1", 165, "3", self.RATES, vrr="automatic")]})
        self.assertEqual(s["apply"], [])
        self.assertEqual(s["bestHz"], 165)
        self.assertFalse(s["turnOnVrr"])

    def test_no_vrr_support(self):
        [s] = qs.best_screens({"screens": [screen("HDMI-A-1", 144, "4", self.RATES, vrr_capable=False)]})
        self.assertEqual(s["apply"], ["output.HDMI-A-1.mode.3"])

    def test_disabled_screens_left_out(self):
        self.assertEqual(qs.best_screens({"screens": [screen("DP-2", 60, "7", self.RATES, enabled=False)]}), [])


if __name__ == "__main__":
    unittest.main()
