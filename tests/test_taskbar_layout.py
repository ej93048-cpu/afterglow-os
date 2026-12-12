"""Tests for the Ember Line taskbar: the default layout and the upgrade from older taskbars.

Runs the Plasma scripts under Node with a stand-in for Plasma's scripting API
(tests/plasma_fake.js), so it checks the scripts' logic, not how Plasma draws the result.

    python3 -m unittest tests/test_taskbar_layout.py
"""
import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FAKE = REPO / "tests/plasma_fake.js"
LAYOUT = REPO / "system_files/usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"
UPDATES = REPO / "system_files/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates"
EMBER = UPDATES / "afterglow-ember-line.js"
NODE = shutil.which("node")

PILLS = ["org.afterglow.nowplaying", "org.afterglow.controllers", "org.afterglow.downloads",
         "org.afterglow.clips"]
STATUS = ["org.afterglow.quicksettings", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock"]
APPS = ["applications:steam.desktop", "applications:discord.desktop"]


def run(panels, *scripts, **extra):
    scenario = dict(panels=panels, **extra)
    out = subprocess.run([NODE, str(FAKE), json.dumps(scenario)] + [str(s) for s in scripts],
                         check=True, capture_output=True, text=True)
    return json.loads(out.stdout)


def w(t, **config):
    return {"type": t, "config": config}


def ordered(panel):
    """Widget types in the bar's saved order (as Plasma would lay them out)."""
    by_id = {x["id"]: x["type"] for x in panel["widgets"]}
    order = panel["config"].get("General", {}).get("AppletOrder")
    if not order:
        return [x["type"] for x in panel["widgets"]]
    ids = [int(i) for i in order.split(";")]
    assert sorted(ids) == sorted(by_id), "AppletOrder must list every widget once"
    return [by_id[i] for i in ids]


def launcher_widget(panel):
    return next(x for x in panel["widgets"] if x["type"] == "org.afterglow.launcher")


def tasks_widget(panel):
    return next(x for x in panel["widgets"] if x["type"] == "org.kde.plasma.icontasks")


HORIZON = [
    {"screen": 0, "location": "top", "height": 44, "widgets": [
        w("org.afterglow.welcome"), *[w(p) for p in PILLS], w("org.kde.plasma.panelspacer"),
        w("org.afterglow.launcher", **{"General": {"showSearch": False, "favorites": "x"},
                                       "Shortcuts": {"global": "Alt+F1"}}),
        w("org.kde.plasma.panelspacer"), w("org.afterglow.quicksettings"),
        w("org.kde.plasma.systemtray", General={"hiddenItems": ["a"], "shownItems": ["b"]}),
        w("org.kde.plasma.digitalclock", Appearance={"use24hFormat": 2, "showSeconds": 1})]},
    {"screen": 0, "location": "bottom", "lengthMode": "fit", "floating": True, "hiding": "dodgewindows",
     "widgets": [w("org.kde.plasma.icontasks", General={"launchers": APPS})]},
]

ISLANDS = [
    {"screen": 0, "location": "bottom", "alignment": "left", "lengthMode": "fit", "floating": True,
     "widgets": [w("org.afterglow.welcome"), w("org.afterglow.launcher", General={"showSearch": True})]},
    {"screen": 0, "location": "bottom", "lengthMode": "fit", "floating": True,
     "widgets": [w("org.kde.plasma.icontasks", General={"launchers": APPS}), w("org.afterglow.nowplaying")]},
    {"screen": 0, "location": "bottom", "alignment": "right", "lengthMode": "fit", "floating": True,
     "widgets": [w("org.afterglow.quicksettings"), w("org.kde.plasma.systemtray"),
                 w("org.kde.plasma.digitalclock")]},
]

ONE_PIECE = [
    {"screen": 0, "location": "bottom", "widgets": [
        w("org.afterglow.launcher"), w("org.kde.plasma.icontasks", General={"launchers": APPS}),
        w("org.kde.plasma.kimpanel"), w("org.kde.plasma.systemtray"), w("org.kde.plasma.digitalclock")]},
]

EXPECTED = (["org.afterglow.welcome"] + PILLS + ["org.kde.plasma.panelspacer", "org.afterglow.launcher",
            "org.kde.plasma.icontasks", "org.kde.plasma.panelspacer"])


@unittest.skipUnless(NODE, "needs node")
class EmberLineLayoutTest(unittest.TestCase):
    def assertEmberLine(self, bar):
        self.assertEqual(bar["location"], "bottom")
        self.assertEqual(bar["lengthMode"], "fill")
        self.assertFalse(bar["floating"])
        self.assertEqual(bar["hiding"], "none")
        self.assertGreaterEqual(bar["height"], 48)
        self.assertEqual(bar["config"]["Afterglow"]["layout"], "ember-line")
        order = ordered(bar)
        self.assertEqual(order[:len(EXPECTED)], EXPECTED)
        self.assertEqual(order[-3:], STATUS)
        self.assertFalse(launcher_widget(bar)["config"]["General"]["showSearch"])

    def test_default_layout(self):
        panels = run([], LAYOUT)
        self.assertEqual(len(panels), 1)
        self.assertEmberLine(panels[0])
        self.assertIn("applications:steam.desktop",
                      tasks_widget(panels[0])["config"]["General"]["launchers"])

    def test_default_layout_untouched_by_every_update(self):
        # A new user gets the default layout, then Plasma may run every update script.
        before = run([], LAYOUT)
        scripts = sorted(UPDATES.glob("*.js"))
        for order in (scripts, list(reversed(scripts))):
            after = run([], LAYOUT, *order)
            self.assertEqual(len(after), 1)
            self.assertEmberLine(after[0])
            self.assertEqual(ordered(after[0]), ordered(before[0]))

    def test_from_horizon(self):
        panels = run(HORIZON, EMBER)
        self.assertEqual(len(panels), 1)
        bar = panels[0]
        self.assertEmberLine(bar)
        # Start itself was kept (its pinned apps and shortcut live on it).
        start = launcher_widget(bar)
        self.assertEqual(start["config"]["General"]["favorites"], "x")
        self.assertEqual(start["config"]["Shortcuts"]["global"], "Alt+F1")
        self.assertEqual(tasks_widget(bar)["config"]["General"]["launchers"], APPS)
        tray = next(x for x in bar["widgets"] if x["type"] == "org.kde.plasma.systemtray")
        self.assertEqual(tray["config"]["General"]["hiddenItems"], ["a"])
        self.assertEqual(tray["config"]["General"]["shownItems"], ["b"])
        clock = next(x for x in bar["widgets"] if x["type"] == "org.kde.plasma.digitalclock")
        self.assertEqual(clock["config"]["Appearance"]["use24hFormat"], 2)
        self.assertEqual(clock["config"]["Appearance"]["showSeconds"], 1)
        self.assertEqual(clock["config"]["Appearance"]["fontFamily"], "Geist")

    def test_from_islands(self):
        panels = run(ISLANDS, EMBER)
        self.assertEqual(len(panels), 1)
        self.assertEmberLine(panels[0])
        self.assertEqual(tasks_widget(panels[0])["config"]["General"]["launchers"], APPS)

    def test_from_one_piece_keeps_input_method_panel(self):
        panels = run(ONE_PIECE, EMBER)
        self.assertEqual(len(panels), 1)
        bar = panels[0]
        self.assertEmberLine(bar)
        self.assertIn("org.kde.plasma.kimpanel", ordered(bar))
        self.assertEqual(tasks_widget(bar)["config"]["General"]["launchers"], APPS)

    def test_any_order_with_the_older_updates(self):
        # Plasma runs pending updates in no fixed order; a PC that skipped versions gets
        # the Ember Line whichever runs first.
        scripts = sorted(UPDATES.glob("*.js"))
        for start in (HORIZON, ISLANDS, ONE_PIECE):
            for order in (scripts, list(reversed(scripts))):
                panels = run(start, *order)
                self.assertEqual(len(panels), 1, [p["widgets"] for p in panels])
                self.assertEmberLine(panels[0])

    def test_runs_once(self):
        once = run(HORIZON, EMBER)
        twice = run(HORIZON, EMBER, EMBER)
        self.assertEqual(ordered(once[0]), ordered(twice[0]))

    def test_two_screens(self):
        second = [dict(p, screen=1) for p in HORIZON]
        panels = run(HORIZON + second, EMBER)
        self.assertEqual(sorted(p["screen"] for p in panels), [0, 1])
        for bar in panels:
            self.assertEmberLine(bar)

    def test_leaves_a_bar_with_someone_elses_widget(self):
        custom = json.loads(json.dumps(HORIZON))
        custom[0]["widgets"].append(w("org.kde.plasma.weather"))
        panels = run(custom, EMBER)
        self.assertEqual(len(panels), 2)
        self.assertEqual(panels[0]["location"], "top")

    def test_leaves_a_screen_with_the_users_own_bottom_panel(self):
        custom = json.loads(json.dumps(HORIZON))
        custom.append({"screen": 0, "location": "bottom", "widgets": [w("org.kde.plasma.weather")]})
        panels = run(custom, EMBER)
        self.assertEqual(len(panels), 3)
        self.assertEqual(panels[0]["location"], "top")

    def test_other_screens_own_panels_are_kept(self):
        mine = [{"screen": 1, "location": "bottom", "widgets": [w("org.kde.plasma.weather")]}]
        panels = run(HORIZON + mine, EMBER)
        self.assertEqual(len(panels), 2)
        self.assertEqual([p["screen"] for p in panels if "Afterglow" in p["config"]], [0])


if __name__ == "__main__":
    unittest.main()
